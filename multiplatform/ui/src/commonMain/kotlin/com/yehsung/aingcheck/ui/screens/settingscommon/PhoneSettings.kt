// 원본: Sources/CheckMobileKit/Me/MeSettingsView.swift · MeSettingsRules.swift · MeSettingsDetailViews.swift @ 242129a82(1.0.32)
//
// 〔판 22 · 대표 #d_Bkuin2BCekCV "설정과 그룹 설정 모두 줄이기"〕 폰 설정 첫 화면은 '이름 · 지금 값 ›' 줄만 — 자주 안 쓰는 알림 · 순위 공개 · 화면 모드는
// 한 단계 안이다. 없어진 기능은 없다: 스위치 · 저장 길 · 설명 글은 안쪽 화면으로 그대로 옮겼다. 두 폰의 글 · 차례가 같다.
// 안드로이드에만 있는 것: '초대 코드' 줄(누르면 그룹 화면의 [초대]와 같은 시트) · 소마 사람의 '소속 센터' 줄.
package com.yehsung.aingcheck.ui.screens.settingscommon

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.text.BlockReportText
import com.yehsung.aingcheck.core.stores.groups.GroupManageText
import com.yehsung.aingcheck.core.stores.me.MeStore
import com.yehsung.aingcheck.core.stores.me.MeText
import com.yehsung.aingcheck.core.stores.me.isSavingRankSwitch
import com.yehsung.aingcheck.core.stores.me.rankSwitchValue
import com.yehsung.aingcheck.core.stores.me.setRankSwitch
import com.yehsung.aingcheck.core.stores.me.showsDuelGroupSwitch
import com.yehsung.aingcheck.core.stores.me.showsGlobalRankSwitches
import com.yehsung.aingcheck.core.stores.messages.FocusScheduleText
import com.yehsung.aingcheck.core.stores.messages.MessagesFocusText
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.core.wire.models.RankBoardKind
import com.yehsung.aingcheck.core.wire.models.RankScope
import com.yehsung.aingcheck.core.wire.models.WeeklyGoalText
import com.yehsung.aingcheck.ui.theme.AingAppearanceMode
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import com.yehsung.aingcheck.ui.theme.AingType

/** 첫 화면 오른쪽 글(두 폰 같은 표 — Swift `MeSettingsRules`). null = 아직 모름 → 비운다(지어내지 않는다). 알림은 [NotificationTwoLayer.firstValue]. */
object SettingsValues {
    /** [group] · [global] = 화면에 서는 스위치들의 값(판마다 하나). 하나라도 모르면 비운다. */
    fun rank(group: List<Boolean?>, global: List<Boolean?>): String? {
        val mine = group.filterNotNull()
        val all = global.filterNotNull()
        if (mine.size != group.size || all.size != global.size || mine.isEmpty()) return null
        return when {
            true !in mine && true !in all -> "안 보임"
            false !in mine && true !in all -> "내 그룹만"
            false !in mine && false !in all -> "내 그룹과 전체"
            else -> "일부만"
        }
    }

    /** 그룹 화면을 안 쓰는 사람의 공개 스위치 둘. */
    fun legacyRank(values: List<Boolean?>): String? {
        val known = values.filterNotNull()
        return when {
            known.size != values.size -> null
            false !in known -> "보임"
            true in known -> "일부만"
            else -> "안 보임"
        }
    }

    fun blocked(count: Int?): String? = count?.let { if (it == 0) "없음" else "${it}명" }

    fun appearance(mode: AingAppearanceMode): String = if (mode == AingAppearanceMode.System) "시스템 설정" else AppearanceText.title(mode)
}

private data class RankRow(val board: String, val header: String)

private val rankRows = listOf(
    RankRow(RankBoardKind.token, MeText.rankTokenHeader),
    RankRow(RankBoardKind.minigame, MeText.rankMiniGameHeader),
    RankRow(RankBoardKind.duel, MeText.rankDuelHeader),
)

private fun MeStore.showsRankGroupCell(board: String): Boolean = board != RankBoardKind.duel || showsDuelGroupSwitch

private fun rankValue(store: MeStore, groupsOpen: Boolean): String? {
    if (!groupsOpen) {
        return SettingsValues.legacyRank(
            listOf(store.tokenUsagePublic.takeIf { store.tokenUsagePublicLoaded }, store.miniGamePublic.takeIf { store.miniGamePublicLoaded }),
        )
    }
    val boards = rankRows.map { it.board }
    return SettingsValues.rank(
        group = boards.filter(store::showsRankGroupCell).map { store.rankSwitchValue(it, RankScope.group) },
        global = if (store.showsGlobalRankSwitches) boards.map { store.rankSwitchValue(it, RankScope.global) } else emptyList(),
    )
}

/** 첫 화면의 1 · 2번 묶음. 계정 · 약관 · 판 번호는 [SettingsScreen] 이 잇는다. */
@Composable
internal fun PhoneSettings(store: MeStore, appearance: AppearanceStore, actions: SettingsActions, notifications: NotificationSettingsModel?, focus: MessagesStore?) {
    val gate by store.context.serverGate.stateFlow.collectAsState()
    val profile by store.context.sessionStore.profileFlow.collectAsState()
    InsetGroup {
        notifications?.let {
            val value = NotificationTwoLayer.firstValue(it.kinds, it.permission, it.prefs, it.blockedChannels)
            LinkRow(MeText.pushSection, value, SettingsTags.ROW_NOTIFICATIONS, onClick = actions::openNotifications)
        }
        LinkRow(MeText.rankSection, rankValue(store, gate.groupsOpen), SettingsTags.ROW_RANK, onClick = actions::openRankVisibility)
        focus?.let { FocusRows(it, actions) }
        // 목록을 받은 뒤에만 안다('없음'이라고 지어내지 않는다).
        val blocked = focus?.takeIf { it.blocksLoaded && !it.blocksServerNotReady }?.blockedPeople?.size
        LinkRow(BlockReportText.blockedListTitle, SettingsValues.blocked(blocked), SettingsTags.ROW_BLOCKED, isLast = true, onClick = actions::openBlockedPeople)
    }

    val goal = store.weeklyGoal
    if (goal != null) LaunchedEffect(goal) { goal.settingsDidAppear() }
    val showsGoal = goal?.showsSettingsRow == true
    val group = profile?.selectedGroup?.takeIf { gate.groupWording }
    val invite = SettingsRules.groupInvite(group, gate.isSuspended).takeIf { it.shareText != null }
    InsetGroup {
        LinkRow(AppearanceText.section, SettingsValues.appearance(appearance.mode), SettingsTags.ROW_APPEARANCE, isLast = !showsGoal && invite == null, onClick = actions::openAppearance)
        if (goal != null && showsGoal) {
            LinkRow(WeeklyGoalText.rowTitle, goal.rowValue, WeeklyGoalTags.ROW, isLast = invite == null, onClick = actions::openWeeklyGoal)
        }
        if (group != null && invite != null) {
            LinkRow(GroupManageText.rowCode, invite.codeText.takeIf { it != "—" }, SettingsTags.ROW_INVITE, isLast = true) { actions.openInvite(group.teamId) }
        }
    }
    if (!showsGoal) WorkNotes()
}

/** 설정 줄 하나 '이름 · 지금 값 ›'. */
@Composable
private fun LinkRow(title: String, value: String?, tag: String, isLast: Boolean = false, onClick: () -> Unit) {
    GroupRow(Modifier.testTag(tag), divider = if (isLast) RowDivider.None else RowDivider.Card, onClick = onClick) { ChevronRowContent(title, value) }
}

/**
 * '집중 모드' 스위치 + (서버가 예약을 받으면) '시간 정해 두기 ›'. 값을 모르면 끈 채 잠근다 · 저장 중에도 잠근다. 서버에 함수가 없으면 줄이 없다.
 * 설명('나도 보낼 수 없어요')은 **켜져 있을 때만** 바로 아래에 선다 — 모르면 메시지가 고장 난 줄 안다. 예약으로 켜져 있으면 '정한 시간이라 7:00까지 켜져 있어요'.
 */
@Composable
private fun FocusRows(focus: MessagesStore, actions: SettingsActions) {
    if (!focus.showsFocusModeSwitch) return
    val value = focus.myFocusMode
    GroupRow {
        ToggleRow(
            MessagesFocusText.settingsTitle, if (value == true) focus.focusScheduleDetail() ?: MessagesFocusText.settingsDetail else null, value == true,
            value != null && !focus.isSavingFocusMode,
            onCheckedChange = { focus.setMyFocusMode(it) },
            modifier = Modifier.testTag(SettingsTags.FOCUS_MODE),
        )
    }
    focus.focusModeNotice?.let { GroupRow { InlineNotice(it, NoticeKind.Error) } }
    if (focus.focusScheduleAvailable == true) {
        LinkRow(FocusScheduleText.row, FocusScheduleText.summary(focus.focusSchedule), FocusScheduleTags.ROW, onClick = actions::openFocusSchedule)
    }
}

/** 안쪽 화면의 틀(제목 · 뒤로는 껍데기의 하위 머리줄). */
@Composable
internal fun SettingsPage(modifier: Modifier, scrollable: Boolean, content: @Composable ColumnScope.() -> Unit) {
    val scroll = if (scrollable) Modifier.verticalScroll(rememberScrollState()) else Modifier
    Column(
        modifier.fillMaxWidth().background(AingTheme.colors.background).then(scroll).padding(horizontal = AingDimens.sideMargin, vertical = AingDimens.rowSpacing),
        verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing),
        content = content,
    )
}

/** 화면 모드(다크 · 라이트 · 시스템 — 고른 행에 체크). */
@Composable
fun AppearanceScreen(appearance: AppearanceStore, modifier: Modifier = Modifier, scrollable: Boolean = true) =
    SettingsPage(modifier, scrollable) { AppearanceChoices(appearance) }

/**
 * 순위 공개: 판 셋(AI 토큰 · 미니게임 · 1:1 대결) × 칸 둘(내 그룹 · 전체) — 맥 설정의 표와 같은 모양. 글자를 크게 쓰면 표가 깨지므로 여섯 줄로 편다.
 * 저장 길은 그대로(MeStore.setRankSwitch). 그룹 화면을 안 쓰는 사람은 예전 공개 스위치 둘.
 */
@Composable
fun RankVisibilityScreen(store: MeStore, modifier: Modifier = Modifier, scrollable: Boolean = true) {
    val gate by store.context.serverGate.stateFlow.collectAsState()
    SettingsPage(modifier, scrollable) {
        when {
            !gate.groupsOpen -> LegacyPrivacyCard(store)
            LocalDensity.current.fontScale >= LARGE_TEXT -> Column(verticalArrangement = Arrangement.spacedBy(AingDimens.space2)) {
                RankBoardGroups(store)
                RankProblems(store)
            }
            else -> {
                RankTable(store)
                RankProblems(store)
            }
        }
    }
}

/** 이 배율부터 표 대신 여섯 줄(한 칸 68dp 에 '내 그룹'이 안 들어간다). */
private const val LARGE_TEXT = 1.5f
private val columnWidth = 68.dp

@Composable
private fun RankTable(store: MeStore) {
    val colors = AingTheme.colors
    val showsGlobal = store.showsGlobalRankSwitches
    val rows = rankRows.filter { showsGlobal || store.showsRankGroupCell(it.board) }
    InsetGroup {
        // 칸 제목은 눈으로만 — 화면 읽기는 스위치마다 'AI 토큰, 내 그룹'으로 읽는다.
        GroupRow(Modifier.clearAndSetSemantics {}) {
            Box(Modifier.weight(1f))
            for (title in listOfNotNull(MeText.rankColumnGroup, MeText.rankColumnGlobal.takeIf { showsGlobal })) {
                Text(title, style = AingType.type13, color = colors.label2, textAlign = TextAlign.Center, maxLines = 1, modifier = Modifier.width(columnWidth))
            }
        }
        for (row in rows) {
            GroupRow(divider = if (row == rows.last()) RowDivider.None else RowDivider.Card) {
                Text(row.header, style = MaterialTheme.typography.bodyLarge, color = colors.label, modifier = Modifier.weight(1f).clearAndSetSemantics {})
                if (store.showsRankGroupCell(row.board)) RankCell(store, row, RankScope.group, MeText.rankColumnGroup) else Box(Modifier.width(columnWidth))
                if (showsGlobal) RankCell(store, row, RankScope.global, MeText.rankColumnGlobal)
            }
        }
    }
    Column(Modifier.padding(horizontal = AingDimens.titleMargin - AingDimens.sideMargin), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(MeText.rankColumnGroupNote, style = AingType.type13, color = colors.label2)
        if (showsGlobal) Text(MeText.rankColumnGlobalNote, style = AingType.type13, color = colors.label2)
    }
}

/** 스위치 한 칸. 값을 모르거나 저장 중이면 잠근다(화면 읽기는 잠긴 스위치도 읽는다). */
@Composable
private fun RankCell(store: MeStore, row: RankRow, scope: String, column: String) {
    val value = store.rankSwitchValue(row.board, scope)
    Box(Modifier.width(columnWidth), contentAlignment = Alignment.Center) {
        Switch(
            checked = value == true,
            onCheckedChange = { store.setRankSwitch(row.board, scope, it) },
            enabled = value != null && !store.isSavingRankSwitch(row.board, scope),
            modifier = Modifier.testTag(SettingsTags.rankSwitch(row.board, scope)).semantics { contentDescription = "${row.header}, $column" },
        )
    }
}
