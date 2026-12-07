// 원본: 없음 — 〔판 14 · B10〕 앱 안 새 글 배너 스토어(feature/phone MessageBannerStore). 아이폰 1.0.25 가 같은 표로 옮긴다.
package com.yehsung.aingcheck.feature.phone.messages

import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.feature.phone.push.PhonePushContent
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class MessageBannerStoreTest {
    private var now = SwiftDate.fromReferenceDate(800_000_000.0)

    private fun TestScope.store(): MessageBannerStore = MessageBannerStore(backgroundScope) { now }

    private fun dm(peer: String, body: String = "안녕") = MessageBanner(PhonePushContent.Message(peer), "보낸이 $peer", body, now)

    private fun room(team: String, body: String = "민지: 점심 뭐 먹어요") = MessageBanner(PhonePushContent.TeamChat(team), "그룹 $team", body, now)

    @Test
    fun showsForFiveSecondsAndHoldingPausesIt() = runTest {
        val s = store()
        var cleared = 0
        s.onCleared = { cleared += 1 }
        s.present(dm("p1"))
        assertEquals("p1", s.current?.peerID)
        advanceTimeBy(4_900)
        runCurrent()
        assertEquals("p1", s.current?.peerID, "5초 전에는 떠 있다")
        s.pauseTimer()
        advanceTimeBy(30_000)
        runCurrent()
        assertEquals("p1", s.current?.peerID, "누르고 있는 동안은 닫히지 않는다")
        s.resumeTimer()
        advanceTimeBy(4_900)
        runCurrent()
        assertEquals("p1", s.current?.peerID, "놓으면 다시 5초")
        advanceTimeBy(200)
        runCurrent()
        assertNull(s.current)
        assertEquals(1, cleared, "닫히면 확성기 배너에 알린다")
    }

    @Test
    fun screenReaderHoldsItUntilClosed() = runTest {
        val s = store()
        s.holdsAutoDismiss = { true }
        s.present(dm("p1"))
        advanceTimeBy(60_000)
        runCurrent()
        assertEquals("p1", s.current?.peerID)
        s.holdsAutoDismiss = { false }
        s.autoDismissHoldChanged()
        advanceTimeBy(5_100)
        runCurrent()
        assertNull(s.current, "화면 읽기를 끄면 다시 5초")
    }

    @Test
    fun aNewerMessageReplacesTheBannerAndRestartsTheClock() = runTest {
        val s = store()
        s.present(dm("p1"))
        advanceTimeBy(4_000)
        s.present(room("t1"))
        assertEquals("t1", s.current?.teamID, "다른 대화의 새 글로 갈아 끼운다")
        advanceTimeBy(4_000)
        runCurrent()
        assertEquals("t1", s.current?.teamID, "갈아 끼우면 5초를 새로 센다")
        advanceTimeBy(1_100)
        runCurrent()
        assertNull(s.current)
    }

    @Test
    fun waitsBehindTheMegaphoneKeepsOnlyTheNewestAndDropsStaleOrViewed() = runTest {
        val s = store()
        var megaphone = true
        var viewing: String? = null
        s.isBlocked = { megaphone }
        s.isViewing = { it.peerID == viewing }
        s.present(dm("p1"))
        s.present(dm("p2", "둘째"))
        assertNull(s.current, "확성기가 떠 있으면 기다린다")
        assertEquals("p2", s.pending?.peerID, "가장 새 글 하나만")
        s.sync()
        assertNull(s.current, "확성기가 아직 떠 있다")
        megaphone = false
        s.sync()
        assertEquals("p2", s.current?.peerID, "확성기가 닫히면 이어서")
        assertNull(s.pending)

        // 기다리는 동안 그 대화를 열었으면 띄우지 않는다.
        s.dismissCurrent()
        megaphone = true
        s.present(dm("p3"))
        viewing = "p3"
        megaphone = false
        s.sync()
        assertNull(s.current)
        assertNull(s.pending)

        // 60초를 넘겨 기다렸으면 버린다.
        megaphone = true
        s.present(dm("p4"))
        now = now.addingTimeInterval(60.5)
        megaphone = false
        s.sync()
        assertNull(s.current, "묵은 글은 늦게 띄우지 않는다")
        assertNull(s.pending)
    }

    @Test
    fun aBusyScreenRefusesAndTakesDownTheBanner() = runTest {
        val s = store()
        var busy = false
        s.isScreenBusy = { busy }
        assertTrue(s.accepts())
        s.present(dm("p1"))
        busy = true
        assertFalse(s.accepts(), "시트 · 대결 판 위에서는 받지 않는다(시스템 알림)")
        s.sync()
        assertNull(s.current, "바빠지면 떠 있던 배너를 내린다")
    }

    @Test
    fun tapClosesAndOpensThatConversation() = runTest {
        val s = store()
        val opened = mutableListOf<PhonePushContent>()
        s.onOpen = { opened += it }
        s.present(room("t9"))
        s.open()
        assertNull(s.current)
        assertEquals(listOf<PhonePushContent>(PhonePushContent.TeamChat("t9")), opened)
        s.open()
        assertEquals(1, opened.size, "닫힌 뒤 누름은 아무 일도 없다")
    }

    @Test
    fun resetClearsEverything() = runTest {
        val s = store()
        var blocked = false
        s.isBlocked = { blocked }
        s.present(dm("p1"))
        blocked = true
        s.present(dm("p2"))
        s.reset()
        assertNull(s.current)
        assertNull(s.pending)
        advanceTimeBy(10_000)
        runCurrent()
    }

    @Test
    fun textMatchesTheMegaphoneCardWords() {
        assertEquals("닫기", MessageBannerText.close)
        assertEquals("대화 열기", MessageBannerText.openAction)
        assertEquals("민지, 굵게 글", MessageBannerText.accessibilityLabel("민지", "**굵게** 글"))
        assertEquals(5.0, MessageBannerRules.displaySeconds)
        assertEquals(60.0, MessageBannerRules.freshnessSeconds)
    }
}
