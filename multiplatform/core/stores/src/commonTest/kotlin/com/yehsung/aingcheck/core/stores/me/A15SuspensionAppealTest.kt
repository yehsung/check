// 〔판 16 다음 · 미룬 A15 · 대표 #d_OMdWyn3EUDJx〕 이용 정지 이의 신청 — 글은 아이폰 CheckCore SuspensionAppeal.swift(d18ff46ea)와 글자까지 같다 ·
// 머리 채우기(쓰던 글은 머리 뒤 · 두 번 눌러도 머리 하나 — 아이폰 V1027ReportDoneAppealTests.appealCopyAndPrefill 과 같은 경우) · 누르면 종류 '요청'.
package com.yehsung.aingcheck.core.stores.me

import com.yehsung.aingcheck.core.rules.text.MessageNoticeText
import com.yehsung.aingcheck.core.stores.games.DuelGroupText
import com.yehsung.aingcheck.core.wire.models.FeedbackKind
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class A15SuspensionAppealTest {
    @Test
    fun theWordsAreTheIPhones() {
        assertEquals("이의 신청", SuspensionAppeal.action)
        assertEquals("이용이 정지된 계정이에요 · 잘못 막혔다면 알려 주세요", SuspensionAppeal.feedbackLine)
        assertEquals("이용 정지 이의: ", SuspensionAppeal.draftPrefix)
        assertEquals(FeedbackKind.request, SuspensionAppeal.feedbackKind)
        // 아이폰 coreBlockedLines(메시지 · 대결)는 글자까지 같은 두 줄이다.
        assertEquals("이용이 잠시 멈춘 계정이에요", MessageNoticeText.suspended)
        assertEquals("이용이 정지된 계정이라 지금은 대결할 수 없어요", DuelGroupText.suspended)
        assertTrue(MessageNoticeText.suspended in SuspensionAppeal.blockedLines)
        assertTrue(DuelGroupText.suspended in SuspensionAppeal.blockedLines)
        assertTrue("이용이 정지된 계정이라 할 수 없어요" in SuspensionAppeal.blockedLines)
        // 정지와 상관없는 안내에는 서지 않는다.
        assertFalse("집중을 끄면 보낼 수 있어요" in SuspensionAppeal.blockedLines)
        assertFalse(SuspensionAppeal.feedbackLine in SuspensionAppeal.blockedLines, "제보 화면 맨 위 줄은 단추를 따로 단다(저절로 서면 둘이 된다)")
    }

    @Test
    fun prefillKeepsTheDraftAndAddsTheHeadOnce() {
        assertEquals("이용 정지 이의: ", SuspensionAppeal.prefilled(""))
        assertEquals("이용 정지 이의: ", SuspensionAppeal.prefilled("  \n "))
        assertEquals("이용 정지 이의: 잘못 막혔어요", SuspensionAppeal.prefilled("잘못 막혔어요"))
        assertEquals("이용 정지 이의: 잘못 막혔어요", SuspensionAppeal.prefilled("  잘못 막혔어요\n"))
        val once = SuspensionAppeal.prefilled("잘못 막혔어요")
        assertEquals(once, SuspensionAppeal.prefilled(once), "두 번 눌러도 머리는 하나")
        assertEquals("이용 정지 이의:", SuspensionAppeal.prefilled("이용 정지 이의:"), "끝 빈칸을 지운 머리도 이미 있는 것으로 본다")
    }

    @Test
    fun tappingSetsRequestAndPrefillsAndAsksForTheEditor() = runTest {
        val h = MeHarness(this) { null }
        val store = h.store
        store.feedbackDraft = "어제 갑자기 막혔어요"
        assertEquals(FeedbackKind.bug, store.feedbackKind)
        store.startSuspensionAppeal()
        assertEquals(FeedbackKind.request, store.feedbackKind)
        assertEquals("이용 정지 이의: 어제 갑자기 막혔어요", store.feedbackDraft)
        assertTrue(store.feedbackAppealFocusPending)
        store.feedbackAppealFocusPending = false
        store.startSuspensionAppeal()
        assertEquals("이용 정지 이의: 어제 갑자기 막혔어요", store.feedbackDraft)
    }
}
