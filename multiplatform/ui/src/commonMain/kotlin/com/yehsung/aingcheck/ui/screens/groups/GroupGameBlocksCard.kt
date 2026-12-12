// 계약: .claude/group-game-limit-1207/CONTRACT-GGL.md §1 · §2 · §3-1 · 인계 HANDOFF-그룹-게임-제한.md §4 '그룹 설정 화면'
// 〔판 14 · 대표 #d_kB9uzStygEhX〕 그룹 설정 '막은 게임' 칸 — 그룹장 · 부그룹장은 §2 목록에 체크 + '모두 막기' + [막은 게임 저장], 그룹원은 읽기만.
// 서버 스위치(features.team_game_blocks)가 켜졌을 때만 선다(꺼짐이면 칸이 없어 서버를 부르지 않는다).
package com.yehsung.aingcheck.ui.screens.groups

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

@Composable
internal fun GroupGameBlocksCard(store: GroupSettingsStore, editable: Boolean) {
    val colors = AingTheme.colors
    val saved = store.gameBlocks
    Column(Modifier.fillMaxWidth().testTag(GroupGameBlockTags.CARD), verticalArrangement = Arrangement.spacedBy(AingDimens.space2)) {
        if (!editable) {
            InsetGroup {
                GroupRow(divider = RowDivider.None, minHeight = AingDimens.rowHeightTwoLine) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(GameBlockText.settingsTitle, style = MaterialTheme.typography.bodyMedium, color = colors.label2, modifier = Modifier.semantics { heading() })
                        Text(gameBlocksSummary(saved), style = MaterialTheme.typography.bodyLarge, color = colors.label, modifier = Modifier.testTag(GroupGameBlockTags.SUMMARY))
                        Text(GameBlockText.settingsMemberNote, style = MaterialTheme.typography.bodySmall, color = colors.label2)
                    }
                }
            }
            return@Column
        }
        val saving = store.isSaving(GroupSettingField.GameBlocks)
        // 고르는 중인 값(저장 전 · 화면을 돌려도 남는다). 저장된 값이 바뀌면(다른 사람이 바꿈 · 저장 실패로 되돌림) 그 값에서 다시 시작.
        val savedRaw = saved.joinToString(",")
        var draftRaw by rememberSaveable(store.teamID, savedRaw) { mutableStateOf(savedRaw) }
        val draft = draftRaw.split(',').filter { it.isNotEmpty() }
        val allOn = GameBlockKeys.all in draft
        InsetGroup {
            GroupRow(divider = RowDivider.Card, minHeight = AingDimens.rowHeightTwoLine) {
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(GameBlockText.settingsTitle, style = MaterialTheme.typography.bodyLarge, color = colors.label, modifier = Modifier.semantics { heading() })
                    Text(GameBlockText.settingsLeaderNote, style = MaterialTheme.typography.bodySmall, color = colors.label2)
                }
            }
            GameBlockCheckRow(GameBlockText.settingsAll, GameBlockText.settingsAllDetail, allOn, enabled = !saving, tag = GroupGameBlockTags.ALL) { on ->
                // 〔12-12 내림 검토〕 '모두 막기'를 끄면 보이는 줄만 비운다 — 내린 게임(GamesTakedown)을 이미 막아 둔 키는 남긴다(줄이 없어 되살릴 길이 없다).
                // 빈 값으로 두면 켰다 끄기만 해도 [저장]이 켜지고, 누르면 맥 · 아이폰에서 막아 둔 언덕 드라이브 · 박치기 축구가 조용히 풀린다.
                draftRaw = if (on) GameBlockKeys.all else saved.filter { GamesTakedown.hides(it) }.joinToString(",")
            }
            // '모두 막기'면 낱개 체크를 모두 켠 채 흐리게(§2) — 풀려면 '모두 막기'를 먼저 끈다.
            // 〔12-11 내림〕 내린 게임(윷놀이 · 줄다리기)은 줄이 없다 — 이미 막아 둔 값은 서버에 그대로 남는다(저장해도 지우지 않는다).
            val rows = GamesTakedown.shownBlockKeys
            rows.forEachIndexed { i, (key, name) ->
                GameBlockCheckRow(
                    name, null, allOn || key in draft, enabled = !saving && !allOn, tag = GroupGameBlockTags.row(key),
                    isLast = i == rows.lastIndex,
                ) { on ->
                    draftRaw = GameBlockKeys.normalized(if (on) draft + key else draft - key).joinToString(",")
                }
            }
        }
        AingButton(
            GameBlockText.settingsSave, AingButtonKind.Tinted, onClick = { store.saveGameBlocks(draft) }, fillsWidth = true,
            enabled = GameBlockKeys.normalized(draft) != saved, busy = saving, modifier = Modifier.testTag(GroupGameBlockTags.SAVE),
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
