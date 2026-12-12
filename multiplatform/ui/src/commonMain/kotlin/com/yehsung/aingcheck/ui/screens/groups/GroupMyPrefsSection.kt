// 계약: server-contract.md §3-2 team_set_my_prefs(p_patch{show_work, notify_muted, chat_muted}) · §1-3 memberships 열 기본값 · PR-02 · PR-05 · NT-02 ·
// MS-06 · WBS WP-08 '그룹별 내 설정'(celebrate 는 두지 않음 — A-26) · 화면 자리 layout-B.md(톱니 맨 위 '나에게만 적용' — 모든 그룹원에게)
package com.yehsung.aingcheck.ui.screens.groups

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import com.yehsung.aingcheck.core.stores.groups.GroupManageText
import com.yehsung.aingcheck.core.stores.groups.GroupPrefField
import com.yehsung.aingcheck.core.stores.groups.GroupSettingsStore
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.settingscommon.AingButton
import com.yehsung.aingcheck.ui.screens.settingscommon.AingButtonKind
import com.yehsung.aingcheck.ui.screens.settingscommon.InlineNotice
import com.yehsung.aingcheck.ui.screens.settingscommon.InsetGroup
import com.yehsung.aingcheck.ui.screens.settingscommon.NoticeKind
import com.yehsung.aingcheck.ui.theme.AingDimens

/**
 * 〔판 10 · WP-08〕 나에게만 적용(그룹마다 내 설정): 이 그룹에 내 근무 보이기(+'근태 관리용이 아니에요') · 이 그룹 알림 끄기 · 대화방 알림 끄기
 * ([chatOpen] — features.team_chat 일 때만) · [그룹 나가기]([onLeave] 가 있을 때 — 폰 새 디자인은 화면 맨 아래 위험 줄). 스위치는 **낙관 반영** — 실패하면 스토어가 되돌리고 한 줄을 세운다.
 * 운영자 관리 그룹(소마)도 이 칸은 그대로 쓴다.
 */
@Composable
fun GroupMyPrefsSection(store: GroupSettingsStore, chatOpen: Boolean, onLeave: (() -> Unit)?, modifier: Modifier = Modifier) {
    Column(modifier.fillMaxWidth().testTag(GroupManageTags.MY_PREFS), verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing)) {
        InsetGroup {
            GroupToggleRow(
                GroupManageText.showWorkTitle, GroupManageText.showWorkDetail, store.showWork, GroupManageTags.PREF_SHOW_WORK,
                enabled = !store.isSaving(GroupPrefField.ShowWork),
            ) { store.setShowWork(it) }
            GroupToggleRow(
                GroupManageText.notifyMutedTitle, GroupManageText.notifyMutedDetail, store.notifyMuted, GroupManageTags.PREF_NOTIFY,
                enabled = !store.isSaving(GroupPrefField.NotifyMuted), isLast = !chatOpen,
            ) { store.setNotifyMuted(it) }
            if (chatOpen) {
                GroupToggleRow(
                    GroupManageText.chatMutedTitle,
                    if (store.notifyMuted) GroupManageText.chatMutedCoveredDetail else GroupManageText.chatMutedDetail,
                    store.chatMuted, GroupManageTags.PREF_CHAT,
                    enabled = !store.isSaving(GroupPrefField.ChatMuted), isLast = true,
                ) { store.setChatMuted(it) }
            }
        }
        store.prefsNotice?.let { InlineNotice(it, NoticeKind.Error) }
        // 〔판 14 출시 전 R24〕 [onLeave] 가 null 이면 [그룹 나가기]는 화면 맨 아래 위험 줄(GroupDangerRow)이 든다.
        if (onLeave != null) {
            AingButton(
                GroupManageText.leaveAction, AingButtonKind.Gray, onClick = onLeave, fillsWidth = true, icon = AppIcon.Logout,
                busy = store.leaveState is com.yehsung.aingcheck.core.stores.groups.GroupLeaveState.Leaving,
                modifier = Modifier.testTag(GroupManageTags.LEAVE),
            )
        }
    }
}
