// 계약: .claude/group-game-limit-1207/CONTRACT-GGL.md §1 · §2 · §3-1 · 인계 HANDOFF-그룹-게임-제한.md §4 '그룹 설정 화면'
// 〔판 14 · 대표 #d_kB9uzStygEhX〕 그룹 설정 '막은 게임' 칸 — 그룹장 · 부그룹장은 §2 목록에 체크 + '모두 막기' + [막은 게임 저장], 그룹원은 읽기만.
// 서버 스위치(features.team_game_blocks)가 켜졌을 때만 선다(꺼짐이면 칸이 없어 서버를 부르지 않는다).
package com.yehsung.aingcheck.ui.screens.groups

import com.yehsung.aingcheck.ui.screens.settingscommon.NoticeKind
import com.yehsung.aingcheck.ui.screens.settingscommon.InlineNotice
import com.yehsung.aingcheck.ui.components.kit.ConfirmSheet
import com.yehsung.aingcheck.core.stores.groups.GroupManageText
import kotlinx.coroutines.launch
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.remember
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material3.Checkbox
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.groupgames.GameBlockKeys
import com.yehsung.aingcheck.core.rules.groupgames.GamesTakedown
import com.yehsung.aingcheck.core.rules.groupgames.GameBlockText
import com.yehsung.aingcheck.core.stores.groups.GroupSettingField
import com.yehsung.aingcheck.core.stores.groups.GroupSettingsStore
import com.yehsung.aingcheck.ui.screens.settingscommon.AingButton
import com.yehsung.aingcheck.ui.screens.settingscommon.AingButtonKind
import com.yehsung.aingcheck.ui.screens.settingscommon.GroupRow
import com.yehsung.aingcheck.ui.screens.settingscommon.InsetGroup
import com.yehsung.aingcheck.ui.screens.settingscommon.RowDivider
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme

object GroupGameBlockTags {
    const val SCREEN = "group-game-blocks-screen"

    /** 그룹 설정의 한 줄('막은 게임 · 3개 ›'). */
    const val ROW = "group-game-blocks-row"
    const val CARD = "group-game-blocks"
    const val ALL = "group-game-blocks-all"
    const val SAVE = "group-game-blocks-save"
    const val SUMMARY = "group-game-blocks-summary"
    fun row(key: String): String = "group-game-blocks-$key"
}

/** 읽기만 보는 사람의 한 줄: 없음 · 모두 · 이름들(§2 차례 · 모르는 키는 뺀다). */
internal fun gameBlocksSummary(keys: List<String>): String {
    val shown = GameBlockKeys.normalized(keys)
    if (shown == listOf(GameBlockKeys.all)) return GameBlockText.settingsAllOn
    // 〔12-11 내림〕 내린 게임은 이름을 말하지 않는다(GamesTakedown).
    val names = shown.filterNot { GamesTakedown.hides(it) }.mapNotNull { GameBlockKeys.name(it) }
    return if (names.isEmpty()) GameBlockText.settingsNone else names.joinToString(" · ")
}

/** 그룹 설정 '막은 게임' 줄의 오른쪽 글: 없음 · 3개 · 모두. 내린 게임은 세지 않는다(두 폰 같은 글). */
internal fun gameBlocksCount(keys: List<String>): String {
    val shown = GameBlockKeys.normalized(keys).filterNot { GamesTakedown.hides(it) }
    return when {
        shown == listOf(GameBlockKeys.all) -> "모두"
        shown.isEmpty() -> "없음"
        else -> "${shown.size}개"
    }
}

/** 바꿀 수 없는 사람(그룹원 · 운영자 관리 그룹 · 정지)이 읽기만 하는 칸. */
@Composable
internal fun GroupGameBlocksSummaryCard(store: GroupSettingsStore) {
    val colors = AingTheme.colors
    InsetGroup(Modifier.testTag(GroupGameBlockTags.CARD)) {
        GroupRow(divider = RowDivider.None, minHeight = AingDimens.rowHeightTwoLine) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(GameBlockText.settingsTitle, style = MaterialTheme.typography.bodyMedium, color = colors.label2, modifier = Modifier.semantics { heading() })
                Text(gameBlocksSummary(store.gameBlocks), style = MaterialTheme.typography.bodyLarge, color = colors.label, modifier = Modifier.testTag(GroupGameBlockTags.SUMMARY))
                Text(GameBlockText.settingsMemberNote, style = MaterialTheme.typography.bodySmall, color = colors.label2)
            }
        }
    }
}

/** 고르는 칸 + [막은 게임 저장]. 고르는 값은 저장 전까지 `GroupsStore.gameBlocksDraft` 에만 있다(저장이 안 되면 그대로 남는다). */
@Composable
internal fun GroupGameBlocksEditor(store: GroupSettingsStore) {
    val colors = AingTheme.colors
    val groups = store.groups
    val saved = groups.savedGameBlocks(store.teamID)
    val current = groups.gameBlocksDraft(store.teamID) ?: store.gameBlocks
    val saving = store.isSaving(GroupSettingField.GameBlocks)
    // 보는 사이 저장된 값이 바뀌면(다른 사람이 바꿈) 그 값에서 다시 시작한다. 처음 설 때는 지우지 않는다 — 다른 길로 나갔다 온 초안이 남아 있다.
    var seen by remember(store.teamID) { mutableStateOf(saved) }
    LaunchedEffect(saved) {
        if (seen != saved) {
            seen = saved
            groups.editGameBlocks(store.teamID, null)
        }
    }
    val allOn = GameBlockKeys.all in current
    Column(Modifier.fillMaxWidth().testTag(GroupGameBlockTags.CARD), verticalArrangement = Arrangement.spacedBy(AingDimens.space2)) {
        InsetGroup {
            GroupRow(divider = RowDivider.Card, minHeight = AingDimens.rowHeightTwoLine) {
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(GameBlockText.settingsTitle, style = MaterialTheme.typography.bodyLarge, color = colors.label, modifier = Modifier.semantics { heading() })
                    Text(GameBlockText.settingsLeaderNote, style = MaterialTheme.typography.bodySmall, color = colors.label2)
                }
            }
            GameBlockCheckRow(GameBlockText.settingsAll, GameBlockText.settingsAllDetail, allOn, enabled = !saving, tag = GroupGameBlockTags.ALL) { on ->
                // 〔12-12 내림 검토〕 '모두 막기'를 끄면 보이는 줄만 비운다 — 내린 게임(GamesTakedown)을 이미 막아 둔 키는 남긴다(줄이 없어 되살릴 길이 없다).
                // 빈 값으로 두면 켰다 끄기만 해도 [저장]이 켜지고, 누르면 맥 · 아이폰에서 막아 둔 게임이 조용히 풀린다.
                groups.editGameBlocks(store.teamID, if (on) listOf(GameBlockKeys.all) else saved.filter { GamesTakedown.hides(it) })
            }
            // '모두 막기'면 낱개 체크를 모두 켠 채 흐리게(§2) — 풀려면 '모두 막기'를 먼저 끈다.
            // 〔12-11 내림〕 내린 게임은 줄이 없다 — 이미 막아 둔 값은 서버에 그대로 남는다(저장해도 지우지 않는다).
            val rows = GamesTakedown.shownBlockKeys
            rows.forEachIndexed { i, (key, name) ->
                GameBlockCheckRow(
                    name, null, allOn || key in current, enabled = !saving && !allOn, tag = GroupGameBlockTags.row(key),
                    isLast = i == rows.lastIndex,
                ) { on -> groups.editGameBlocks(store.teamID, if (on) current + key else current - key) }
            }
        }
        AingButton(
            GameBlockText.settingsSave, AingButtonKind.Tinted, onClick = { store.saveGameBlocks(current) }, fillsWidth = true,
            enabled = groups.hasUnsavedGameBlocks(store.teamID), busy = saving, modifier = Modifier.testTag(GroupGameBlockTags.SAVE),
        )
    }
}

/**
 * 〔판 22 · 설정 줄이기〕 그룹 설정 › '막은 게임'. 저장하지 않고 뒤로 가면(머리 단추 · 시스템 뒤로 — [systemBack] 을 껍데기가 잇는다) 저장할지 묻는다.
 * [저장]이 안 되면 이 화면에 남고 까닭이 아래 한 줄로 선다. 보는 사이 부그룹장에서 내려왔으면 읽기만.
 */
@Composable
fun GroupGameBlocksScreen(
    store: GroupSettingsStore,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    scrollable: Boolean = true,
    systemBack: @Composable (enabled: Boolean, onBack: () -> Unit) -> Unit = { _, _ -> },
) {
    val gate = rememberServerGate(store.groups)
    val scope = rememberCoroutineScope()
    val editable = store.canEditGameBlocks(gate)
    // 저장이 도는 동안은 묻지 않는다 — 나가도 저장은 끝까지 가고, 안 되면 고른 값이 남는다.
    val dirty = editable && store.groups.hasUnsavedGameBlocks(store.teamID) && !store.isSaving(GroupSettingField.GameBlocks)
    var asks by rememberSaveable { mutableStateOf(false) }
    systemBack(dirty && !asks) { asks = true }
    Column(modifier.fillMaxSize().background(AingTheme.colors.background).testTag(GroupGameBlockTags.SCREEN)) {
        GroupTopBar(GameBlockText.settingsTitle, { if (dirty) asks = true else onBack() })
        if (store.summary == null) return@Column
        val scroll = if (scrollable) Modifier.verticalScroll(rememberScrollState()) else Modifier
        Column(Modifier.fillMaxWidth().then(scroll).then(GroupBodyPadding), verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing)) {
            if (editable) GroupGameBlocksEditor(store) else if (store.gameBlocksShown(gate)) GroupGameBlocksSummaryCard(store)
            store.notice?.let { InlineNotice(it, if (store.noticeIsError) NoticeKind.Error else NoticeKind.Info, Modifier.testTag(GroupManageTags.NOTICE)) }
        }
    }
    if (asks) {
        ConfirmSheet(
            title = GroupManageText.gameBlocksAskSave,
            confirmText = GroupManageText.gameBlocksSave,
            cancelText = GroupManageText.gameBlocksDiscard,
            destructive = false,
            onConfirm = {
                asks = false
                store.saveGameBlocks(store.groups.gameBlocksDraft(store.teamID).orEmpty())?.let { job ->
                    scope.launch {
                        job.join()
                        if (!store.noticeIsError) onBack()
                    }
                }
            },
            // [저장 안 함]만 버린다. 시트 밖을 누르거나 쓸어 내리면 그대로 고르던 화면이다.
            onCancel = {
                asks = false
                store.groups.editGameBlocks(store.teamID, null)
                onBack()
            },
            onDismiss = { asks = false },
            confirmTag = GroupManageTags.CONFIRM,
            cancelTag = GroupManageTags.CONFIRM_CANCEL,
        )
    }
}

@Composable
private fun GameBlockCheckRow(title: String, detail: String?, checked: Boolean, enabled: Boolean, tag: String, isLast: Boolean = false, onChange: (Boolean) -> Unit) {
    val colors = AingTheme.colors
    GroupRow(
        modifier = Modifier.testTag(tag).toggleable(value = checked, enabled = enabled, role = Role.Checkbox, onValueChange = onChange),
        divider = if (isLast) RowDivider.None else RowDivider.Card,
        minHeight = if (detail != null) AingDimens.rowHeightTwoLine else AingDimens.rowHeight,
    ) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, style = MaterialTheme.typography.bodyLarge, color = if (enabled) colors.label else colors.label2)
            if (detail != null) Text(detail, style = MaterialTheme.typography.bodySmall, color = colors.label2)
        }
        // 줄 전체가 누름 자리 — 체크 상자는 그림만(onCheckedChange = null: 화면 읽기가 줄 하나로 읽는다).
        Checkbox(checked = checked, onCheckedChange = null, enabled = enabled, modifier = Modifier.padding(start = AingDimens.space2))
    }
}
