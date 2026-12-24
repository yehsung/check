// 계약: server-contract.md §3-3 team_person_ranking(p_team_id, p_week_offset 0~6) · §13-6 I(rows[].person) (g1) · WBS WP-10 '사람별 순위' ·
//       layout-B.md(순위 탭 그룹 칩 = 그 그룹 사람별 순위 · 지금 탭과 그룹 고르기가 함께 움직임)
//
// 〔판 10 · WP-10〕 순위 탭 리그 판의 [내 그룹] — 고른 그룹 안 사람별 주간 근무 순위. 머리(그룹 이름 · 주 + 주 이동 ‹ ›) · 한 줄 안내(근태 관리 아님) ·
// 줄(순위 원 · 얼굴 · 이름 · 시간). 빈 자리: 그룹 없음 · 들어오기 전 주 · 기록 없음 · 실패([다시 시도]). 판정은 스토어(PersonRankingState ·
// RankingsScreenRules.peopleEmpty)에 있고 이 파일은 그리기만 한다.
// 〔다듬기 3〕 줄(내 줄 빼고)을 누르면 사람 시트 — [메시지 보내기] · [신고] · [차단] · [신고하고 차단](아이폰 1.0.20). 신고는 report_target 'profile',
// [신고하고 차단]은 신고가 ok 일 때만 차단(MessagesStore.submitProfileReport), [차단]은 1:1 차단 확인 시트를 지난다.
package com.yehsung.aingcheck.ui.screens.rankings

import com.yehsung.aingcheck.ui.components.ReportDrafts
import com.yehsung.aingcheck.ui.components.kit.RankList
import com.yehsung.aingcheck.core.stores.groups.GroupHomeRules
import com.yehsung.aingcheck.core.stores.now.NowTeamRoster
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.text.GroupReportText
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.core.stores.messages.blockPeer
import com.yehsung.aingcheck.core.stores.messages.reportOpensFeedbackInstead
import com.yehsung.aingcheck.core.stores.messages.reportSheetDidDisappear
import com.yehsung.aingcheck.core.stores.messages.submitProfileReport
import com.yehsung.aingcheck.core.stores.rankings.RankingsScope
import com.yehsung.aingcheck.core.stores.rankings.RankingsStore
import com.yehsung.aingcheck.core.stores.rankings.RankingsText
import com.yehsung.aingcheck.core.wire.models.PersonRankRow
import com.yehsung.aingcheck.ui.components.ModalPresenceMark
import com.yehsung.aingcheck.core.stores.profile.PersonProfileOrigin
import com.yehsung.aingcheck.core.stores.profile.PersonProfileText
import com.yehsung.aingcheck.ui.screens.profile.PersonProfileDeps
import com.yehsung.aingcheck.ui.screens.profile.PersonProfileHost
import com.yehsung.aingcheck.ui.screens.profile.PersonProfileRequest
import com.yehsung.aingcheck.ui.screens.profile.canOpen
import com.yehsung.aingcheck.ui.screens.groups.GroupPersonSheet
import com.yehsung.aingcheck.ui.screens.groups.GroupPhotoIcon
import com.yehsung.aingcheck.ui.screens.groups.GroupReportSheet
import com.yehsung.aingcheck.ui.screens.messages.MessagesBlockConfirmSheet
import com.yehsung.aingcheck.ui.screens.settingscommon.InsetGroup
import com.yehsung.aingcheck.ui.screens.settingscommon.InlineNotice
import com.yehsung.aingcheck.ui.screens.settingscommon.NoticeKind
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

/**
 * 〔다듬기 3〕 사람 시트의 재료(폰 조립이 넣는다 — 아이폰 1.0.20 GroupPersonSheet). [messages] 는 차단 · 신고(report_target 'profile')의 문,
 * [openConversation] 은 [메시지 보내기](그 사람과의 1:1 대화로 — 메시지 탭).
 * 〔다음 판 · 프로필 12-05〕 [profile] 이 있으면 줄을 누르면 옛 사람 시트 대신 프로필 시트가 열리고 **내 줄도 열린다**([내 프로필 고치기]).
 */
/**
 * [presence] 〔새 디자인 3단계 §1-6〕 그 그룹의 지금 근무 명단(지금 탭이 같은 그룹을 받았을 때만 — 다르거나 모르면 null: 상태 줄 없이 한 줄).
 * 서버를 따로 부르지 않는다(지금 탭 스토어가 이미 받은 값).
 */
class RankingsPersonDeps(
    val messages: MessagesStore,
    val profile: PersonProfileDeps? = null,
    val presence: ((teamID: String) -> NowTeamRoster?)? = null,
    val openConversation: (String) -> Unit,
)

object PersonSheetTags {
    fun row(userID: String): String = "rankings-person:$userID"
    const val NOTICE = "rankings-person-notice"
}

/** 사람 시트의 지금 장(사람 시트 → 신고 · 신고하고 차단 · 차단 확인). */
private enum class PersonStep { Menu, Report, ReportAndBlock, Block }

/** 사람별 순위 판(리그 판 [내 그룹]). [person] 이 있으면 내 줄이 아닌 줄을 눌러 사람 시트를 연다. */
@Composable
internal fun PersonRankingSection(
    store: RankingsStore,
    me: RankingsMyFace,
    scope: CoroutineScope,
    person: RankingsPersonDeps? = null,
    groupPhotos: Boolean = false,
    /** 〔새 디자인 3단계 §1-6〕 폰 순위 탭: 머리 대신 기간 줄('이번 주 · n명' + 넘기기) · 긴 설명 없음 · 줄은 키트 C16(56 · 얼굴 40). */
    phone: Boolean = false,
) {
    val colors = AingTheme.colors
    val people = store.people
    val group = store.peopleGroup
    val team = store.peopleTeamID
    var picked by remember { mutableStateOf<Pair<String, String>?>(null) }
    var profilePicked by remember { mutableStateOf<PersonProfileRequest?>(null) }
    val profile = person?.profile
    var notice by remember { mutableStateOf<String?>(null) }
    Column(Modifier.testTag(RankingsTags.PEOPLE)) {
        // 〔판 13 · 그룹 사진 #21〕 '<그룹 이름> · <주>' 머리 앞 18dp 표지(그룹을 알 때 · 폰만 — Windows 는 groupPhotos 꺼짐). 표지 말은 숨김(머리 글자).
        val headerIcon: (@Composable () -> Unit)? = if (groupPhotos && group != null) {
            { GroupPhotoIcon(group.photoPath, group.name?.takeIf { it.isNotEmpty() } ?: RankingsText.scopeGroup, 18.dp) }
        } else null
        if (phone) {
            PhonePeriodLine(RankingsText.peoplePeriod(people.weekKey, people.now, group?.memberCount)) {
                if (team != null) {
                    PhonePeriodStepper(
                        people.canStepBack, people.canStepForward, RankingsText.previousWeek, RankingsText.nextWeek,
                        previous = { store.stepPeopleWeek(-1) }, next = { store.stepPeopleWeek(1) },
                    )
                }
            }
        } else {
            SectionHeader(RankingsText.peopleTitle(group?.name, people.weekKey, people.now), leading = headerIcon) {
                if (team != null) {
                    PeriodStepper(
                        people.canStepBack, people.canStepForward, RankingsText.previousWeek, RankingsText.nextWeek,
                        previous = { store.stepPeopleWeek(-1) }, next = { store.stepPeopleWeek(1) },
                    )
                }
            }
            Text(
                RankingsText.peopleNote, style = MaterialTheme.typography.bodySmall, color = colors.label2,
                modifier = Modifier.padding(horizontal = 4.dp).padding(bottom = 8.dp),
            )
        }
        notice?.let { InlineNotice(it, NoticeKind.Info, Modifier.padding(bottom = 8.dp).testTag(PersonSheetTags.NOTICE)) }
        val rows = if (team != null && people.teamID == team) people.ordered else emptyList()
        // 〔§1-6〕 폰 사람 줄 상태('근무 중 · 1시간 20분째' · '쉬는 중') — 지금 탭 명단이 이 그룹일 때만.
        val presence = if (phone && team != null) person?.presence?.invoke(team)?.let { r -> (r.working + r.resting).associateBy { it.id } } else null
        if (rows.isEmpty()) {
            EmptyCard(RankingsScreenRules.peopleEmpty(store)) { if (team != null) scope.launch { people.load(team) } }
        } else {
            if (people.state.hasFailed) InlineNotice(RankingsText.peopleFailed, NoticeKind.Warning, Modifier.padding(bottom = 8.dp))
            // 내 줄이 맨 위면 강조 바탕이 둥근 모서리 밖으로 새지 않게 자른다.
            InsetGroup(Modifier.clip(RoundedCornerShape(AingDimens.groupRadius))) {
                RankList(rows.indices.maxOfOrNull { people.displayRank(it, rows[it]) }) { rows.forEachIndexed { index, row ->
                    val isMe = RankingsScreenRules.isMe(row.person.userId, store.myUserID)
                    // 〔다듬기 3〕 내 줄 · 그룹 문이 닫힌 동안은 누를 수 없다(사람 시트는 group 모드 화면에만).
                    // 〔프로필 12-05〕 프로필 재료가 있으면 내 줄까지 프로필로 연다(문이 닫혔으면 그대로 못 누름).
                    val opens = when {
                        profile != null -> if (team != null && profile.canOpen(row.person.userId, store.groupsOpen)) {
                            {
                                notice = null
                                profilePicked = PersonProfileRequest(
                                    row.person.userId, personName(row), PersonProfileOrigin.Rankings, team,
                                    avatarURL = row.person.avatarUrl, character = row.person.character,
                                )
                            }
                        } else null
                        person != null && !isMe && store.groupsOpen && row.person.userId.isNotEmpty() -> {
                            { notice = null; picked = row.person.userId to personName(row) }
                        }
                        else -> null
                    }
                    if (phone) {
                        val name = personName(row)
                        PhonePersonRow(
                            people.displayRank(index, row), name, row.person.userId, row.person.avatarUrl, row.person.character, row.weekSeconds ?: 0,
                            isMe, if (isMe) me else null,
                            status = presence?.get(row.person.userId)?.let(GroupHomeRules::status),
                            dividerInset = phoneDivider(index, rows.lastIndex) { i -> RankingsScreenRules.isMe(rows[i].person.userId, store.myUserID) },
                            onClick = opens,
                            onClickLabel = if (profile != null && opens != null) PersonProfileText.openHint else null,
                            tag = if (opens != null) PersonSheetTags.row(row.person.userId) else null,
                        )
                    } else {
                        PersonRow(
                            people.displayRank(index, row), row, isMe, if (isMe) me else null, index == rows.lastIndex, opens,
                            opensProfile = profile != null && opens != null,
                        )
                    }
                } }
            }
        }
    }
    val profileTarget = profilePicked
    if (profile != null && profileTarget != null) {
        PersonProfileHost(profile, profileTarget, onDone = { line ->
            profilePicked = null
            if (line != null) notice = line
        })
    }
    val target = picked
    if (person != null && target != null) {
        PersonSheetHost(person, target.first, target.second, onDone = { line ->
            picked = null
            if (line != null) notice = line
        })
    }
}

/** 사람 시트 한 벌(아래 시트 하나 안에서 장을 바꾼다 — 사람 시트 · 신고 · 신고하고 차단 · 차단 확인). [onDone] 의 글은 화면에 세울 한 줄(없으면 null). */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun PersonSheetHost(deps: RankingsPersonDeps, userID: String, name: String, onDone: (String?) -> Unit) {
    val messages = deps.messages
    var step by remember(userID) { mutableStateOf(PersonStep.Menu) }
    val scope = rememberCoroutineScope()
    DisposableEffect(messages, userID) { onDispose { messages.reportSheetDidDisappear() } }
    // 정지 판정은 서버 문 흐름이다 — 읽어 두어야 문이 바뀌면 시트가 다시 그려진다.
    messages.context.serverGate.stateFlow.collectAsState().value
    fun backToMenu() {
        messages.reportSheetDidDisappear()
        step = PersonStep.Menu
    }
    ModalPresenceMark()
    ModalBottomSheet(
        onDismissRequest = { if (!messages.isSendingReport) onDone(null) },
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = AingTheme.colors.surface,
    ) {
        when (step) {
            PersonStep.Menu -> GroupPersonSheet(
                name = name,
                onMessage = {
                    onDone(null)
                    deps.openConversation(userID)
                },
                onReport = { step = PersonStep.Report },
                onBlock = { step = PersonStep.Block },
                onReportAndBlock = { step = PersonStep.ReportAndBlock },
                onClose = { onDone(null) },
            )
            PersonStep.Report, PersonStep.ReportAndBlock -> {
                val andBlock = step == PersonStep.ReportAndBlock
                GroupReportSheet(
                    title = GroupReportText.profileTitle(name),
                    isSending = messages.isSendingReport,
                    notice = messages.reportNotice,
                    andBlock = andBlock,
                    suspended = messages.reportOpensFeedbackInstead,
                    key = "profile:$userID:$andBlock",
                    onSubmit = { reason, detail ->
                        // 신고가 ok 로 돌아온 뒤에만 차단한다(스토어 한 곳 — submitProfileReport).
                        scope.launch { if (ReportDrafts.sending("profile:$userID:$andBlock") { messages.submitProfileReport(userID, reason, detail, alsoBlock = andBlock) }) onDone(GroupReportText.done) }
                    },
                    onClose = ::backToMenu,
                )
            }
            PersonStep.Block -> MessagesBlockConfirmSheet(
                peerName = name,
                onConfirm = {
                    messages.blockPeer(userID)
                    onDone(null)
                },
                onClose = ::backToMenu,
            )
        }
    }
}

private fun personName(row: PersonRankRow): String = row.person.displayName?.takeIf { it.isNotEmpty() } ?: RankingsScreenText.unnamedPerson

@Composable
private fun PersonRow(rank: Int, row: PersonRankRow, isMe: Boolean, me: RankingsMyFace?, isLast: Boolean, onClick: (() -> Unit)? = null, opensProfile: Boolean = false) {
    val colors = AingTheme.colors
    val name = personName(row)
    val seconds = row.weekSeconds ?: 0
    RankRow(
        rank, isMine = isMe, isLast = isLast, faceBase = 30.dp, minHeight = 48.dp,
        description = RankingsText.peopleRowAccessibility(rank, name, seconds, isMe),
        face = { RowFace(name, row.person.userId, row.person.avatarUrl, 30.dp, me, characterHint = row.person.character) },
        content = {
            Row(verticalAlignment = Alignment.CenterVertically) {
                NameLine(name, null, if (isMe) listOf(RankingsChip.Me) else emptyList(), Modifier.weight(1f))
                Spacer(Modifier.width(8.dp))
                Text(RankingsText.peopleValue(seconds), style = MaterialTheme.typography.labelLarge, color = colors.label, maxLines = 1)
            }
        },
        onClick = onClick,
        tag = if (onClick != null) PersonSheetTags.row(row.person.userId) else null,
        // 프로필 시트를 여는 줄은 나머지 입구처럼 '프로필 보기'(검토 D).
        onClickLabel = if (opensProfile) PersonProfileText.openHint else null,
    )
}

private val RankingsScreenText.unnamedPerson: String get() = "사용자"

// ---------------------------------------------------------------- 범위 칸 · 그룹 칩 · 전체 순위 켜기(맨 위 — B안)

/** 맨 위 [전체 | 내 그룹](판마다 따로 기억 — 스토어 `scopeFor`). */
@Composable
internal fun RankingsScopePicker(store: RankingsStore, modifier: Modifier = Modifier) {
    val scopes = RankingsScope.entries
    SingleChoiceSegmentedButtonRow(modifier.fillMaxWidth()) {
        scopes.forEachIndexed { index, option ->
            SegmentedButton(
                selected = store.currentScope == option,
                onClick = { store.selectScope(option) },
                shape = SegmentedButtonDefaults.itemShape(index, scopes.size),
                modifier = Modifier.testTag(RankingsTags.SCOPE_PREFIX + option.rawValue),
                icon = {},
            ) { Text(RankingsText.scopeTitle(option), maxLines = 1) }
        }
    }
}

/** [내 그룹] 아래 그룹 칩(지금 탭과 같은 고른 그룹 — 고르면 지금 탭 칩도 바뀐다). 토큰 · 미니게임은 첫 칩이 '모든 그룹'. */
@Composable
internal fun RankingsGroupChips(store: RankingsStore, modifier: Modifier = Modifier, groupPhotos: Boolean = false) {
    val selected = store.selectedChipGroupID
    Row(
        modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (store.groupChipsIncludeAll) {
            RankingsChipButton(RankingsText.allGroupsChip, selected = selected == null, tag = RankingsTags.ALL_GROUPS_CHIP) { store.selectChip(null) }
        }
        for (group in store.myGroups) {
            val name = group.name?.takeIf { it.isNotEmpty() } ?: RankingsText.scopeGroup
            // 〔판 13 · 그룹 사진 #15〕 칩 글자 앞 18dp 표지(폰만). 칩이 말을 정하므로 표지 말은 숨김.
            RankingsChipButton(
                name, selected = selected == group.teamId, tag = RankingsTags.CHIP_PREFIX + group.teamId,
                photo = if (groupPhotos) ({ GroupPhotoIcon(group.photoPath, name, 18.dp) }) else null,
            ) { store.selectChip(group.teamId) }
        }
    }
}

@Composable
private fun RankingsChipButton(text: String, selected: Boolean, tag: String, photo: (@Composable () -> Unit)? = null, tap: () -> Unit) {
    val colors = AingTheme.colors
    val shape = CircleShape
    val base = Modifier.heightIn(min = 34.dp).testTag(tag)
        .clickable(role = Role.Tab, onClick = tap)
        .clearAndSetSemantics {
            contentDescription = text
            this.selected = selected
            role = Role.Tab
            onClick(label = null) { tap(); true }
        }
    val styled = if (selected) base.background(colors.accentFill, shape) else base.background(colors.surface, shape).border(1.dp, colors.separator, shape)
    Box(styled.padding(start = if (photo != null) 8.dp else 14.dp, end = 14.dp), contentAlignment = Alignment.Center) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            photo?.invoke()
            Text(
                text, style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.SemiBold),
                color = if (selected) colors.onAccentFill else colors.label, maxLines = 1,
            )
        }
    }
}

/** '전체 순위 공개를 켜면 켠 사람끼리 볼 수 있어요 [켜기]'(§13-6 H — 서버는 빈 배열, 판단은 내 스위치). */
@Composable
internal fun RankingsOptInCard(store: RankingsStore, scope: CoroutineScope) {
    OptInCard(saving = store.switches.saving.isNotEmpty(), notice = store.switches.notice, modifier = Modifier.testTag(RankingsTags.OPT_IN_CARD)) {
        scope.launch { store.optInGlobal() }
    }
}

/** 켜기 안내 한 장(순위 탭 · 게임 탭 대결 순위가 함께 쓴다). */
@Composable
fun OptInCard(saving: Boolean, notice: String?, modifier: Modifier = Modifier, onOptIn: () -> Unit) {
    val colors = AingTheme.colors
    InsetGroup(modifier) {
        Column(Modifier.fillMaxWidth().padding(AingDimens.cardPadding), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(RankingsText.optInTitle, style = MaterialTheme.typography.titleSmall, color = colors.label)
            Text(RankingsText.optInBody, style = MaterialTheme.typography.bodySmall, color = colors.label2)
            Box(
                Modifier.padding(top = 4.dp).heightIn(min = 36.dp).background(colors.accentFill, CircleShape)
                    .clickable(enabled = !saving, role = Role.Button, onClick = onOptIn).testTag(RankingsTags.OPT_IN_BUTTON)
                    .padding(horizontal = 16.dp),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    if (saving) RankingsText.optInSaving else RankingsText.optInButton,
                    style = MaterialTheme.typography.labelLarge, color = colors.onAccentFill, maxLines = 1,
                )
            }
            notice?.let { InlineNotice(it, NoticeKind.Error) }
        }
    }
}
