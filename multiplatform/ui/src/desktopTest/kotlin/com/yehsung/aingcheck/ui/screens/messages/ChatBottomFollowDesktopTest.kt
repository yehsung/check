// 〔판 13 · HANDOFF-대화방-손보기.md 6번〕 바닥 따라가기 부품(ChatBottomFollow) — 다른 화면에 갔다 돌아와 목록 자리가 되살아난 경우.
// 목록 자리(LazyListState)는 저장돼 되살아나지만 따라가기 판정은 새로 선다. 첫 잼이 이미 올린 자리면 '읽는 중'으로 받아야
// 돌아온 뒤 첫 새 글에 맨 밑으로 끌려 내려가지 않는다. 맨 밑에서 새로 열면 지금처럼 따라간다.
package com.yehsung.aingcheck.ui.screens.messages

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.material3.Text
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import kotlin.test.Test
import kotlin.test.assertFalse
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class)
class ChatBottomFollowDesktopTest {
    private fun measure(startIndex: Int): ChatBottomFollow {
        var follow: ChatBottomFollow? = null
        runComposeUiTest {
            val state = LazyListState(firstVisibleItemIndex = startIndex)
            setContent {
                follow = rememberChatBottomFollow(state)
                LazyColumn(Modifier.size(300.dp, 400.dp), state = state, reverseLayout = true) {
                    items(80) { i -> Text("줄 $i", Modifier.fillMaxWidth().height(40.dp)) }
                }
            }
            waitForIdle()
        }
        return requireNotNull(follow)
    }

    // 없으면: 되살아난 첫 잼이 '내용이 자람'으로 넘어가 맨 밑 근처로 남는다 → 돌아온 뒤 첫 새 글에 끌려 내려간다.
    @Test
    fun restoredScrolledUpPlaceCountsAsReading() {
        val follow = measure(startIndex = 30)
        assertFalse(follow.arrived(isMine = false, count = 1), "되살아난 읽던 자리에서 새 글에 맨 밑으로 따라갔다")
        assertTrue(follow.showsButton)
        assertTrue(follow.count == 1)
    }

    @Test
    fun openingAtTheBottomStillFollows() {
        val follow = measure(startIndex = 0)
        assertTrue(follow.arrived(isMine = false, count = 2), "맨 밑에서 연 목록이 새 글을 따라가지 않았다")
        assertFalse(follow.showsButton)
    }
}
