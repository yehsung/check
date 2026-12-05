// 〔판 13 · HANDOFF-대화방-손보기.md 6번〕 바닥 따라가기(1:1 · 그룹 대화방 한 벌) — '새 글 N개 ↓' 개수와 따라가기 판정.
package com.yehsung.aingcheck.core.stores.messages

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class MessagesScrollFollowTest {
    /** 줄 수 [rows] 인 목록을 바닥에서 [distance] 만큼 올린 자리로 잰다. */
    private fun MessagesScrollFollow.at(rows: Int, distance: Double, viewportChanged: Boolean = false) =
        measured(contentHeight = rows.toDouble(), distanceToBottom = distance, viewportChanged = viewportChanged)

    @Test
    fun atTheBottomNewMessagesAreFollowed() {
        val f = MessagesScrollFollow()
        f.at(20, 0.0)
        assertTrue(f.lastItemChanged(isMine = false, arrived = 2))
        assertFalse(f.showsNewMessageButton)
        assertEquals(0, f.unseenCount)
        // 맨 밑에서 60 안쪽(조금 올린 자리)도 바닥이다.
        f.at(22, 40.0)
        f.at(22, 50.0)
        assertTrue(f.lastItemChanged(isMine = false))
    }

    // 없으면(예전 판정): 단추는 서지만 몇 개 왔는지 모른다 · 두 번째 도착이 개수를 더하지 않는다.
    @Test
    fun readingUpKeepsPlaceAndCountsWhatArrived() {
        val f = MessagesScrollFollow()
        f.at(20, 0.0)
        f.at(20, 400.0) // 같은 줄 수에서 멀어짐 = 사람이 올림
        assertFalse(f.isNearBottom)
        assertFalse(f.lastItemChanged(isMine = false, arrived = 2))
        assertTrue(f.showsNewMessageButton)
        assertEquals(2, f.unseenCount)
        f.at(22, 400.0) // 새 줄이 붙어 줄 수만 바뀜 — 여전히 읽는 중
        assertFalse(f.lastItemChanged(isMine = false, arrived = 1))
        assertEquals(3, f.unseenCount)
        assertEquals("새 글 3개 ↓", MessagesScrollFollow.newMessageButtonTitle(f.unseenCount))
        // 스스로 맨 밑까지 내리면 단추가 사라지고 개수는 0.
        f.at(23, 0.0)
        assertFalse(f.showsNewMessageButton)
        assertEquals(0, f.unseenCount)
    }

    @Test
    fun myOwnMessageAlwaysFollowsAndClearsTheCount() {
        val f = MessagesScrollFollow()
        f.at(20, 0.0)
        f.at(20, 400.0)
        f.lastItemChanged(isMine = false, arrived = 4)
        assertEquals(4, f.unseenCount)
        // 새로 붙은 줄 가운데 내 글이 있으면(남의 글과 함께 받아져도) 따라간다.
        assertTrue(f.lastItemChanged(isMine = true, arrived = 1))
        assertFalse(f.showsNewMessageButton)
        assertEquals(0, f.unseenCount)
        assertTrue(f.isNearBottom)
    }

    @Test
    fun olderPagesOnTopOrKeyboardAreNotScrollingUp() {
        val f = MessagesScrollFollow()
        f.at(20, 0.0)
        // 위에 지난 쪽이 붙어 줄 수가 늘었다(바닥에서 멀어진 것처럼 재져도) — 올림이 아니다.
        f.at(70, 900.0)
        assertTrue(f.isNearBottom)
        assertTrue(f.lastItemChanged(isMine = false))
        // 키보드로 틀 높이가 바뀌었다 — 올림이 아니다.
        f.at(71, 0.0)
        f.at(71, 300.0, viewportChanged = true)
        assertTrue(f.isNearBottom)
    }

    @Test
    fun theButtonResetsTheCount() {
        val f = MessagesScrollFollow()
        f.at(20, 0.0)
        f.at(20, 400.0)
        f.lastItemChanged(isMine = false, arrived = 5)
        f.jumpedToBottom()
        assertFalse(f.showsNewMessageButton)
        assertEquals(0, f.unseenCount)
    }

    @Test
    fun buttonTitleIsTheSameOnThreeDevices() {
        assertEquals("새 글 ↓", MessagesScrollFollow.newMessageButtonTitle(0))
        assertEquals("새 글 1개 ↓", MessagesScrollFollow.newMessageButtonTitle(1))
        assertEquals("새 글 99개 ↓", MessagesScrollFollow.newMessageButtonTitle(99))
        assertEquals("새 글 99+개 ↓", MessagesScrollFollow.newMessageButtonTitle(100))
        assertEquals("새 글 2개로 이동", MessagesScrollFollow.newMessageButtonAccessibility(2))
        assertEquals("새 글로 이동", MessagesScrollFollow.newMessageButtonAccessibility(0))
    }
}
