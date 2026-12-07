// 계약: server-contract.md §3-8 · WBS WP-14 · layout-B.md('[확성기]는 먼저 보낼 그룹 하나를 고르고') · 가정 A-10 (g1)
//
// 〔판 10 · WP-14〕 확성기 그룹 조각 — 작성 시트의 '보낼 그룹'(둘 이상이면 칩 · 하나면 이름 고정 · 결과 모르는 요청을 쥔 동안 잠금)과 지난 확성기의
// 그룹 칩 줄([내 그룹 전부] · 그룹마다). 판정은 코어(MegaphoneStore · MegaphoneFeedStore · MessagesMegaphoneScope)에 있고 여기는 그리기와 누름만 한다.
package com.yehsung.aingcheck.ui.screens.messages

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.disabled
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.text.MegaphoneFeedText
import com.yehsung.aingcheck.core.rules.text.MegaphoneText
import com.yehsung.aingcheck.core.stores.messages.MegaphoneGroupChoice
import com.yehsung.aingcheck.core.stores.messages.MegaphoneStore
import com.yehsung.aingcheck.ui.screens.groups.GroupPhotoIcon
import com.yehsung.aingcheck.ui.screens.groups.groupPhotosShown
import com.yehsung.aingcheck.ui.theme.AingTheme

/** 〔판 10 · WP-14〕 확성기 그룹 조각의 표식(계측 · 스냅숏 시험이 찾는다). */
object MegaphoneGroupTags {
    const val PICKER = "megaphone-group-picker"
    const val FIXED = "megaphone-group-fixed"
    const val LOCKED = "megaphone-group-locked"
    fun choice(teamID: String) = "megaphone-group-$teamID"
    const val FEED_CHIPS = "megaphone-feed-chips"
    const val FEED_ALL = "megaphone-feed-chip-all"
    fun feedChip(teamID: String) = "megaphone-feed-chip-$teamID"
    fun feedTag(id: String) = "megaphone-feed-group-tag-$id"
    fun feedHide(id: String) = "megaphone-feed-hide-$id"
    const val FEED_HIDE_CONFIRM = "megaphone-feed-hide-confirm"
    const val FEED_NOTICE = "megaphone-feed-notice"
}

/**
 * 작성 시트의 '보낼 그룹'(group 모드만 — legacy 면 아무것도 그리지 않는다). 그룹이 둘 이상이면 칩(고르면 정보를 다시 읽는다), 하나면 이름만 고정.
 * 결과 모르는 요청 id 를 쥔 동안([MegaphoneStore.isTeamLocked]) 칩을 끄고 까닭 한 줄을 붙인다.
 */
@Composable
internal fun MegaphoneGroupPicker(mega: MegaphoneStore, modifier: Modifier = Modifier) {
    val scope = mega.groupScope
    if (!scope.groupMode || scope.groups.isEmpty()) return
    val colors = AingTheme.colors
    Column(modifier.fillMaxWidth().testTag(MegaphoneGroupTags.PICKER), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(MegaphoneText.groupPickerTitle, style = MaterialTheme.typography.labelLarge, color = colors.label2)
        if (mega.showsGroupChoices) {
            val locked = mega.isTeamLocked
            Row(
                Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                val photos = groupPhotosShown()
                for (group in scope.groups) {
                    MegaphoneChip(
                        group.name, selected = group.teamID == mega.selectedTeamID, enabled = !locked,
                        tag = MegaphoneGroupTags.choice(group.teamID),
                        photoPath = group.photoPath.takeIf { photos }, photoShown = photos,
                    ) { mega.selectTeam(group.teamID) }
                }
            }
            if (locked) {
                Text(MegaphoneText.groupLocked, style = MaterialTheme.typography.bodySmall, color = colors.label2,
                    modifier = Modifier.testTag(MegaphoneGroupTags.LOCKED))
            }
        } else {
            val only: MegaphoneGroupChoice = scope.groups.first()
            val photos = groupPhotosShown()
            MegaphoneChip(only.name, selected = true, enabled = false, tag = MegaphoneGroupTags.FIXED, photoPath = only.photoPath.takeIf { photos }, photoShown = photos, onClick = null)
        }
    }
}

/** 지난 확성기 그룹 칩 줄 — [내 그룹 전부] + 그룹마다. [selected] 가 null 이면 첫 칩. */
@Composable
internal fun MegaphoneFeedChips(groups: List<MegaphoneGroupChoice>, selected: String?, modifier: Modifier = Modifier, onSelect: (String?) -> Unit) {
    Row(
        modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).testTag(MegaphoneGroupTags.FEED_CHIPS),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        MegaphoneChip(MegaphoneFeedText.allGroupsChip, selected = selected == null, enabled = true, tag = MegaphoneGroupTags.FEED_ALL) { onSelect(null) }
        val photos = groupPhotosShown()
        for (group in groups) {
            MegaphoneChip(
                group.name, selected = selected == group.teamID, enabled = true, tag = MegaphoneGroupTags.feedChip(group.teamID),
                photoPath = group.photoPath.takeIf { photos }, photoShown = photos,
            ) {
                onSelect(group.teamID)
            }
        }
    }
}

/** 칩 하나(순위 탭 그룹 칩과 같은 모양 — 고른 칩은 채움, 나머지는 테두리). [onClick] 이 null 이면 누를 수 없는 이름표. */
@Composable
private fun MegaphoneChip(
    text: String,
    selected: Boolean,
    enabled: Boolean,
    tag: String,
    /** 〔판 13 · 그룹 사진 #14〕 칩 앞 18dp 표지 — [photoShown](앞머리 있음 = 폰)일 때만 그린다(Windows 는 지금 칩 그대로). */
    photoPath: String? = null,
    photoShown: Boolean = false,
    onClick: (() -> Unit)?,
) {
    val colors = AingTheme.colors
    val shape = CircleShape
    val tap = onClick?.takeIf { enabled }
    var base = Modifier.heightIn(min = 34.dp).testTag(tag)
    if (tap != null) base = base.clickable(role = Role.Tab, onClick = tap)
    base = base.clearAndSetSemantics {
        contentDescription = text
        this.selected = selected
        role = Role.Tab
        if (tap != null) onClick(label = null) { tap(); true } else disabled()
    }
    val styled = if (selected) base.background(colors.accentFill, shape) else base.background(colors.surface, shape).border(1.dp, colors.separator, shape)
    Box(styled.padding(start = if (photoShown) 8.dp else 14.dp, end = 14.dp).alpha(if (enabled || selected) 1f else 0.5f), contentAlignment = Alignment.Center) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            if (photoShown) GroupPhotoIcon(photoPath, text, 18.dp)
            Text(
                text, style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.SemiBold),
                color = if (selected) colors.onAccentFill else colors.label, maxLines = 1,
            )
        }
    }
}
