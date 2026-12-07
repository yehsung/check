package com.yehsung.aingcheck.ui.components

import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import kotlinx.coroutines.launch

object AingPullRefreshTags {
    const val BOX = "aing-pull-refresh"
}

/**
 * 〔판 13 · B04〕 주요 탭(지금 · 메시지 · 순위 · 나 · 그룹 목록)의 당겨서 새로고침 한 벌 — 아이폰 `.refreshable { await … }` 의 짝.
 * 회전자는 [onRefresh] 가 끝날 때까지 돈다(도는 동안 또 당기면 새로 부르지 않는다).
 *
 * [onRefresh] 가 null 이면 **아무 틀도 씌우지 않고** [content] 만 그린다 — Windows 플라이아웃(기능 동결) · 스냅숏은 판 12 그림 · 동작 그대로다.
 * 당기는 몸은 [content] 의 스크롤 칸이다 — 내용이 짧아도 화면 어디서든 당겨지게 스크롤 칸이 높이를 다 쓰게 둔다(부르는 쪽 몫).
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AingPullRefresh(
    onRefresh: (suspend () -> Unit)?,
    modifier: Modifier = Modifier,
    contentAlignment: Alignment = Alignment.TopCenter,
    content: @Composable () -> Unit,
) {
    if (onRefresh == null) {
        content()
        return
    }
    val scope = rememberCoroutineScope()
    val latest by rememberUpdatedState(onRefresh)
    var refreshing by remember { mutableStateOf(false) }
    PullToRefreshBox(
        isRefreshing = refreshing,
        onRefresh = {
            if (!refreshing) {
                refreshing = true
                scope.launch {
                    try { latest() } finally { refreshing = false }
                }
            }
        },
        modifier = modifier.testTag(AingPullRefreshTags.BOX),
        contentAlignment = contentAlignment,
    ) { content() }
}
