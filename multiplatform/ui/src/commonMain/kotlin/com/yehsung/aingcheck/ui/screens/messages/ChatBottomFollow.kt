// 〔판 13 · 대표 12-06 "단톡 읽다가 새 글 올라올때 맨밑으로 스크롤 강제로 안 내려가게 해주세요" — HANDOFF-대화방-손보기.md 6번〕
// 1:1 대화(ConversationScreen)와 그룹 대화방(TeamChatRoomScreen)이 함께 쓰는 바닥 따라가기 부품: 목록 자리 재기 + '새 글 N개 ↓' 단추.
// 판정은 코어 MessagesScrollFollow 한 벌이다(맨 밑 60dp 안이면 따라감 · 올려 읽는 중이면 자리를 지키고 단추 · 내 글은 언제나 따라감).
//  · 재는 식은 1:1 판 6 그대로다: 뒤집힌 목록의 첫 줄(맨 아래)이 보이면 그 밀린 거리, 아니면 아주 멂. 줄 수가 바뀌거나 틀 높이가 바뀐 것은
//    '올림'이 아니다(위에 지난 글이 저절로 붙거나 키보드가 올라와도 따라가기가 꺼지지 않는다).
//  · 단추는 목록 위에 겹친 상자에 둔다 — 목록 줄로 넣으면 번호 0 과 키 붙잡기가 바뀌어 맨 밑 판정과 저절로 불러오기가 함께 흔들린다.
package com.yehsung.aingcheck.ui.screens.messages

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.messages.MessagesScrollFollow
import com.yehsung.aingcheck.ui.theme.AingTheme
import com.yehsung.aingcheck.ui.components.kit.glassEdge
import com.yehsung.aingcheck.ui.components.kit.liquidGlass

/** 바닥 따라가기 한 벌 — 코어 판정([follow]) + 화면이 읽는 값(단추를 세우는가 · 개수). 코어 값을 바꾼 뒤 [sync] 로 화면 값에 옮긴다. */
internal class ChatBottomFollow(val follow: MessagesScrollFollow = MessagesScrollFollow()) {
    var showsButton by mutableStateOf(false)
        private set
    var count by mutableIntStateOf(0)
        private set

    fun sync() {
        showsButton = follow.showsNewMessageButton
        count = follow.unseenCount
    }

    /** 아래에 줄이 붙었다 — 따라가야 하면 true(부르는 쪽이 맨 밑으로 굴린다). */
    fun arrived(isMine: Boolean, count: Int): Boolean = follow.lastItemChanged(isMine, count).also { sync() }

    /** 단추를 눌렀다 · 방을 처음 열었다 · 받은 줄이 통째로 바뀌었다 — 맨 밑에서 다시 선다. */
    fun jumped() {
        follow.jumpedToBottom()
        sync()
    }
}

/** [listState](뒤집힌 목록 — 번호 0 이 맨 아래)의 자리를 재어 따라가기 판정에 알린다. [key] 가 바뀌면(다른 방) 새로 선다. */
@Composable
internal fun rememberChatBottomFollow(listState: LazyListState, key: Any? = null): ChatBottomFollow {
    val state = remember(key) { ChatBottomFollow() }
    val density = LocalDensity.current.density
    LaunchedEffect(listState, state) {
        var lastViewport = 0
        var first = true
        snapshotFlow { Triple(listState.firstVisibleItemIndex, listState.firstVisibleItemScrollOffset, listState.layoutInfo.viewportSize.height to listState.layoutInfo.totalItemsCount) }
            .collect { (index, offset, sizes) ->
                val (viewport, count) = sizes
                val distance = if (index == 0) offset / density.toDouble() else 1e6
                state.follow.measured(contentHeight = count.toDouble() + 1.0, distanceToBottom = distance, viewportChanged = viewport != lastViewport)
                // 첫 잼이 이미 위로 올린 자리면(다른 화면 — 프로필 등 — 에 갔다 돌아와 목록 자리가 되살아남) 그 자리를 '읽는 중'으로 받는다.
                // 첫 잼은 '내용이 자람'으로 쳐서 올림을 모르고 넘어가므로, 같은 크기로 한 번 더 재 읽는 중을 세운다(없으면 돌아온 뒤 첫 새 글에 끌려 내려간다).
                if (first && distance > MessagesScrollFollow.nearBottomThreshold) {
                    state.follow.measured(contentHeight = count.toDouble() + 1.0, distanceToBottom = distance)
                }
                first = false
                lastViewport = viewport
                state.sync()
            }
    }
    return state
}

/** 〔새 디자인 3단계〕 폰 새 글 알약의 보이는 높이(누르는 자리는 MessagesScrollFollow.newMessageButtonMinHeight 44). */
private val NEW_MESSAGE_PILL = 36.dp

/** '새 글 N개 ↓' 단추(목록 위 겹친 상자의 아래 가운데). 누르면 [onTap] — 부르는 쪽이 [ChatBottomFollow.jumped] 하고 맨 밑으로 굴린다. */
@Composable
internal fun ChatNewMessagesButton(count: Int, tag: String, onTap: () -> Unit, modifier: Modifier = Modifier, floating: Boolean = false) {
    val colors = AingTheme.colors
    if (floating) {
        // 〔새 디자인 3단계 · 아이폰 ChatNewMessagesButton 96a50e02〕 보이는 알약 36 · 떠 있는 작은 유리(안드로이드 = 불투명 surface + 테 · 위 빛 —
        // 토스트 C21 과 같은 면) · 누르는 자리 44(알약 위아래로 4씩) · 아래 4.
        Box(
            modifier
                .padding(bottom = 4.dp)
                .heightIn(min = MessagesScrollFollow.newMessageButtonMinHeight.dp)
                .clickable(onClick = onTap)
                .semantics { contentDescription = MessagesScrollFollow.newMessageButtonAccessibility(count) }
                .testTag(tag),
            contentAlignment = Alignment.Center,
        ) {
            Box(
                // 〔판 18 · 맑은 유리 2번〕 바탕 = 떠 있는 유리(반투명 + 밝은 테) — 캡슐 모양 그대로.
                Modifier.heightIn(min = NEW_MESSAGE_PILL).liquidGlass(CircleShape, dense = true).padding(horizontal = 14.dp),
                contentAlignment = Alignment.Center,
            ) {
                Text(MessagesScrollFollow.newMessageButtonTitle(count), style = MaterialTheme.typography.bodySmall.copy(fontWeight = FontWeight.Bold), color = colors.accent)
            }
        }
        return
    }
    Box(
        modifier
            .padding(bottom = 8.dp)
            .heightIn(min = MessagesScrollFollow.newMessageButtonMinHeight.dp)
            .background(colors.glass, CircleShape)
            .clickable(onClick = onTap)
            .semantics { contentDescription = MessagesScrollFollow.newMessageButtonAccessibility(count) }
            .padding(horizontal = 16.dp)
            .testTag(tag),
        contentAlignment = Alignment.Center,
    ) {
        Text(MessagesScrollFollow.newMessageButtonTitle(count), style = MaterialTheme.typography.bodySmall.copy(fontWeight = FontWeight.Bold), color = colors.accent)
    }
}

/**
 * 〔판 18 · 맑은 유리 · 모바일 디자인 2차 확인 12-20〕 폰 대화방 바닥 흐려 사라짐 — 화면 바닥부터 입력 알약 위 [CHAT_BOTTOM_FADE_ABOVE] 까지
 * 바탕색 그라데이션(아래 100% · 위 0%). 알약과 화면 바닥 사이 틈으로 말풍선 글이 잘린 채 보이지 않고 대화가 부드럽게 사라진다.
 * 목록 위 · 알약 아래에 깐다(1:1 · 그룹 대화방 같은 꼴). [composerHeight] = 바닥에서 알약 줄 위 끝까지.
 */
@Composable
internal fun ChatBottomFade(composerHeight: Dp, modifier: Modifier = Modifier) {
    if (composerHeight <= 0.dp) return
    val background = AingTheme.colors.background
    Box(
        modifier
            .fillMaxWidth()
            .height(composerHeight + CHAT_BOTTOM_FADE_ABOVE)
            .background(Brush.verticalGradient(0f to background.copy(alpha = 0f), 1f to background)),
    )
}

/** 바닥 흐림이 입력 알약 위로 더 올라가는 높이. */
internal val CHAT_BOTTOM_FADE_ABOVE = 12.dp
