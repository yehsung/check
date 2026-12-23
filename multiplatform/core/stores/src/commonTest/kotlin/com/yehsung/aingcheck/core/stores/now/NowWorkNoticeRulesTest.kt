// 〔판 16 · 12-18 7번 · 20번〕 근무 단추 아래 지난 안내 걷기 · 개인 카드 '○○ 그룹 승인 기다리는 중'.
package com.yehsung.aingcheck.core.stores.now

import com.yehsung.aingcheck.core.wire.models.GroupOutgoingRequest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class NowWorkNoticeRulesTest {
    @Test
    fun noticesFollowTheWorkStateTheyWereSaidIn() {
        assertEquals(true, NowWorkNoticeRules.expectedOpen(NowText.workStarted))
        assertEquals(true, NowWorkNoticeRules.expectedOpen(NowText.workResumed))
        assertEquals(true, NowWorkNoticeRules.expectedOpen(NowText.alreadyWorkingOnMac))
        assertEquals(false, NowWorkNoticeRules.expectedOpen(NowText.workStopped))
        assertEquals(false, NowWorkNoticeRules.expectedOpen(NowText.idleClosed("9:05")))
        assertEquals(false, NowWorkNoticeRules.expectedOpen(NowText.workNeeds(true)))
        assertNull(NowWorkNoticeRules.expectedOpen(NowText.workChanged))
        // '근무를 시작했어요' — 맥에서 끝내면(근무 안 함) 사라진다 · 다음 날도 사라진다.
        assertTrue(NowWorkNoticeRules.visible(true, "2026-12-18", seenOpen = true, isOpen = true, today = "2026-12-18"))
        assertFalse(NowWorkNoticeRules.visible(true, "2026-12-18", seenOpen = true, isOpen = false, today = "2026-12-18"))
        assertFalse(NowWorkNoticeRules.visible(true, "2026-12-18", seenOpen = true, isOpen = true, today = "2026-12-19"))
        // '근무를 끝냈어요' — 맥에서 다시 시작하면 사라진다.
        assertFalse(NowWorkNoticeRules.visible(false, "2026-12-18", seenOpen = false, isOpen = true, today = "2026-12-18"))
        // 세울 때 카드가 옛 상태(근무 중)였다가 새로 읽혀 글과 맞게 바뀌면 그대로 둔다('이미 근무가 끝나 있어요').
        assertTrue(NowWorkNoticeRules.visible(false, "2026-12-18", seenOpen = true, isOpen = false, today = "2026-12-18"))
        // 상태가 그대로면 글과 어긋나 보여도 걷지 않는다(새로 읽기 전 · 서버와 카드가 잠시 다를 때).
        assertTrue(NowWorkNoticeRules.visible(false, "2026-12-18", seenOpen = true, isOpen = true, today = "2026-12-18"))
        // 상태를 가리지 않는 글은 상태가 바뀌면 걷는다 · 날짜도 본다.
        assertTrue(NowWorkNoticeRules.visible(null, "2026-12-18", seenOpen = false, isOpen = false, today = "2026-12-18"))
        assertFalse(NowWorkNoticeRules.visible(null, "2026-12-18", seenOpen = false, isOpen = true, today = "2026-12-18"))
        assertFalse(NowWorkNoticeRules.visible(null, "2026-12-18", seenOpen = false, isOpen = false, today = "2026-12-19"))
    }

    @Test
    fun pendingJoinLineNamesTheLatestRequest() {
        assertNull(NowPendingJoin.line(emptyList()))
        val a = GroupOutgoingRequest("r1", "t1", "아침 운동", "2026-12-17T01:00:00Z")
        val b = GroupOutgoingRequest("r2", "t2", "아잉 연구소", "2026-12-18T01:00:00Z")
        assertEquals("아침 운동 그룹 승인 기다리는 중", NowPendingJoin.line(listOf(a)))
        assertEquals("아잉 연구소 그룹 외 1곳 승인 기다리는 중", NowPendingJoin.line(listOf(a, b)))
        assertEquals("아침 운동 그룹 외 1곳 승인 기다리는 중", NowPendingJoin.line(listOf(a, GroupOutgoingRequest("r3", "t3", null, "2026-12-18T02:00:00Z"))), "이름 없는 요청은 이름으로 쓰지 않는다")
        assertEquals("그룹 1곳 승인 기다리는 중", NowPendingJoin.line(listOf(GroupOutgoingRequest("r3", "t3", " ", null))), "이름을 모르면 곳 수만(아이폰과 같다)")
    }
}
