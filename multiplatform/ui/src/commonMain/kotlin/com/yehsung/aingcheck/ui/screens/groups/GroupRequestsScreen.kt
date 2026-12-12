// 계약: server-contract.md §3-2 team_requests · team_request_decide(ok · forbidden · not_found · full · limit_teams) · §13-6 I(그룹 밖 사람 =
// 별명 · 캐릭터만 — 사진 · 상태메시지 null) · WBS WP-08 '요청' · 화면 자리 layout-B.md(초대 시트 아래 가입 요청 목록 [거절][승인])
package com.yehsung.aingcheck.ui.screens.groups

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.groups.GroupLoadState
import com.yehsung.aingcheck.core.stores.groups.GroupManageText
import com.yehsung.aingcheck.core.stores.groups.GroupRequestsStore
import com.yehsung.aingcheck.core.stores.messages.MobileLoadText
import com.yehsung.aingcheck.core.stores.messages.MobileRelativeTime
import com.yehsung.aingcheck.core.wire.models.GroupJoinRequest
import com.yehsung.aingcheck.core.wire.models.ServerInstant
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.session.kit.PersonAvatar
import com.yehsung.aingcheck.ui.screens.session.kit.rememberNow
import com.yehsung.aingcheck.ui.screens.settingscommon.AingButton
import com.yehsung.aingcheck.ui.screens.settingscommon.AingButtonKind
import com.yehsung.aingcheck.ui.screens.settingscommon.AingCard
import com.yehsung.aingcheck.ui.screens.settingscommon.EmptyStateView
import com.yehsung.aingcheck.ui.screens.settingscommon.GroupRow
import com.yehsung.aingcheck.ui.screens.settingscommon.InlineNotice
import com.yehsung.aingcheck.ui.screens.settingscommon.InsetGroup
import com.yehsung.aingcheck.ui.screens.settingscommon.LoadFailureRow
import com.yehsung.aingcheck.ui.screens.settingscommon.LoadingRow
import com.yehsung.aingcheck.ui.screens.settingscommon.NoticeKind
import com.yehsung.aingcheck.ui.screens.settingscommon.RowDivider
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme

/**
 * 〔판 10 · WP-08〕 받은 가입 요청(그룹장 · 부그룹장): 줄마다 별명 · 캐릭터 · 언제 · [거절] · [받기]. 받을 수 없으면(인원 꽉 참 · 그 사람 그룹 5개)
 * 그 줄 아래 빨간 한 줄. 실시간 `team`(새 요청)은 team_mine 의 `pending_requests` 를 바꾸고, 이 화면은 그 수가 바뀔 때 다시 읽는다.
 */
@Composable
fun GroupRequestsScreen(store: GroupRequestsStore, onBack: () -> Unit, modifier: Modifier = Modifier, scrollable: Boolean = true) {
    val colors = AingTheme.colors
    val pending = store.summary?.pendingRequests
    // 정지 · 역할이 바뀌면 [받기]/[거절]을 끈다(판정은 서버 — forbidden · suspended).
    val canDecide = store.permissions(rememberServerGate(store.groups)).canManageRequests
    LaunchedEffect(store, pending) { store.load() }
    val now = rememberNow(store.context.clock, everySeconds = 60)
    Column(modifier.fillMaxSize().background(colors.background).testTag(GroupManageTags.REQUESTS)) {
        GroupTopBar(GroupManageText.requestsTitle, onBack)
        val scroll = if (scrollable) Modifier.verticalScroll(rememberScrollState()) else Modifier
        Column(Modifier.fillMaxWidth().then(scroll).then(GroupBodyPadding), verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing)) {
            store.notice?.let { InlineNotice(it, if (store.noticeIsError) NoticeKind.Error else NoticeKind.Info, Modifier.testTag(GroupManageTags.NOTICE)) }
            val items = store.items
            when {
                items.isNotEmpty() -> InsetGroup {
                    items.forEachIndexed { i, row -> GroupRequestRow(store, row, now, canDecide, isLast = i == items.lastIndex) }
                }
                store.loadState == GroupLoadState.Loading || store.loadState == GroupLoadState.Idle -> AingCard { LoadingRow(MobileLoadText.retrying) }
                store.loadState == GroupLoadState.Failed -> AingCard {
                    LoadFailureRow(GroupManageText.requestsFailed, MobileLoadText.retry) { store.load() }
                }
                else -> AingCard { EmptyStateView(AppIcon.PersonAdd, GroupManageText.requestsEmptyTitle, GroupManageText.requestsEmptyDetail) }
            }
        }
    }
}

/** 요청 한 줄(가입 요청 화면 · 초대 시트 아래 목록이 같이 쓴다). [canDecide] 가 거짓이면 단추를 끈다. */
@Composable
internal fun GroupRequestRow(
    store: GroupRequestsStore,
    row: GroupJoinRequest,
    now: com.yehsung.aingcheck.core.wire.SwiftDate,
    canDecide: Boolean,
    isLast: Boolean,
) {
    val colors = AingTheme.colors
    val name = GroupRequestsStore.personName(row)
    val busy = row.requestId in store.deciding
    val rowNotice = store.rowNotices[row.requestId]
    Column(Modifier.fillMaxWidth().testTag(GroupManageTags.requestRow(row.requestId))) {
        GroupRow(divider = if (isLast || rowNotice != null) RowDivider.None else RowDivider.Inset(68.dp), minHeight = AingDimens.rowHeightTwoLine) {
            PersonAvatar(name, row.user?.userId, row.user?.avatarUrl, 40.dp, characterHint = row.user?.character)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(name, style = MaterialTheme.typography.bodyLarge, color = colors.label, maxLines = 1, overflow = TextOverflow.Ellipsis)
                ServerInstant.parse(row.createdAt)?.let { at ->
                    Text(MobileRelativeTime.text(at, now), style = MaterialTheme.typography.bodySmall, color = colors.label2)
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                AingButton(
                    GroupManageText.reject, AingButtonKind.Gray, onClick = { store.reject(row.requestId) }, small = true, enabled = !busy && canDecide,
                    modifier = Modifier.testTag(GroupManageTags.reject(row.requestId)),
                )
                AingButton(
                    GroupManageText.accept, AingButtonKind.Tinted, onClick = { store.accept(row.requestId) }, small = true, busy = busy, enabled = canDecide,
                    modifier = Modifier.testTag(GroupManageTags.accept(row.requestId)),
                )
            }
        }
        if (rowNotice != null) {
            Text(
                rowNotice,
                style = MaterialTheme.typography.bodySmall,
                color = colors.danger,
                modifier = Modifier.padding(start = 68.dp, end = AingDimens.cardPadding, bottom = 10.dp).testTag(GroupManageTags.requestNotice(row.requestId)),
            )
        }
    }
}
