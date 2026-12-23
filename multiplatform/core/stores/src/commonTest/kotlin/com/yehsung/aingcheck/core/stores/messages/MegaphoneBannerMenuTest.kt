// 원본: 없음 — 〔판 15 · 대표 결재 #d_UMZl7FceLmbN · #d_XUlH4NKXHOvx〕 받은 확성기 배너 ··· (SPEC .claude/mobile-design-1207/megaphone-report-1212 §3 · §5-1 · §9 · §12).
// 코어: 메뉴 붙들기(그 배너 한 장 · 60초 상한 · 새지 않음) · dismiss(확성기 id) · dropSender · 알림을 눌러 다시 띄우기 · 차단한 사람 거름 · 메뉴 규칙 표.
package com.yehsung.aingcheck.core.stores.messages

import com.yehsung.aingcheck.core.rules.text.MegaphoneBanner
import com.yehsung.aingcheck.core.rules.text.MegaphoneBannerRules
import com.yehsung.aingcheck.core.wire.SwiftDate
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class MegaphoneBannerMenuTest {
    private class Rig(val h: StoreHarness, val store: MegaphoneBannerStore, val timers: BannerTimers)

    private suspend fun TestScope.rig(rows: (BannerTimers) -> List<String> = { emptyList() }): Rig {
        val timers = BannerTimers()
        val h = StoreHarness(this) { r -> if (r.rpcName == "megaphone_inbox") Reply.Json("[" + rows(timers).joinToString(",") + "]") else null }
        h.signIn()
        val store = MegaphoneBannerStore(TestMegaphoneHost(h.session), h.storeScope, h.prefs, clock = { timers.now }, schedule = timers.schedule)
        return Rig(h, store, timers)
    }

    // 없으면: 메뉴를 열어 두고 고르는 사이 1분이 지나 배너가 올라가고, 카드 손짓의 '뗌'이 시계를 다시 건다(§3-2).
    @Test
    fun menuHoldStopsClockAndIgnoresGestureResume() = runTest {
        val r = rig { t -> listOf(inboxRow("m-1", "g-1", 5.0, t.now)) }
        r.store.refresh()
        r.timers.advance(10.0)
        r.store.setMenuOpen(true, "g-1")
        assertTrue(r.store.isMenuHeld)
        r.timers.advance(55.0)
        assertEquals("g-1", r.store.current?.megaphoneID, "메뉴가 열린 동안 1분이 지나 닫혔다")
        r.store.resumeTimer()   // 카드 손짓의 뗌
        r.timers.advance(3.5)
        assertEquals("g-1", r.store.current?.megaphoneID, "메뉴가 열린 동안 손짓의 뗌이 시계를 다시 걸었다")
        r.store.setMenuOpen(false, "g-1")
        assertFalse(r.store.isMenuHeld)
        r.timers.advance(49.8)
        assertEquals("g-1", r.store.current?.megaphoneID, "닫으면 남은 시간(50초)부터 다시 세야 한다")
        r.timers.advance(0.3)
        assertNull(r.store.current, "메뉴를 닫은 뒤 남은 시간이 지났는데 떠 있다")
    }

    // 없으면: 닫힘 알림을 못 받으면(항목을 고르며 카드가 빠짐 등) 깃발이 남아 배너가 영영 안 닫힌다(검토 §12-2).
    @Test
    fun menuHoldReleasesItselfAfterOneMinute() = runTest {
        val r = rig { t -> listOf(inboxRow("m-1", "g-1", 5.0, t.now)) }
        r.store.refresh()
        r.timers.advance(58.5)
        r.store.setMenuOpen(true, "g-1")
        r.timers.advance(MegaphoneBannerRules.displaySeconds - 0.1)
        assertTrue(r.store.isMenuHeld, "기준선: 상한 전에 풀렸다")
        r.timers.advance(0.2)
        assertFalse(r.store.isMenuHeld, "60초 상한이 붙들기를 안 풀었다")
        r.timers.advance(2.8)
        assertEquals("g-1", r.store.current?.megaphoneID, "상한 뒤에는 남은 시간(1.5초)이 아니라 최소 3초를 센다")
        r.timers.advance(0.3)
        assertNull(r.store.current)
    }

    // 없으면: 붙들기가 다음 배너로 새어 그 배너가 시트 · 대결 화면 위에 저절로 안 닫히고 남는다(검토 §12-2).
    @Test
    fun menuHoldNeverLeaksToAnotherBanner() = runTest {
        var deferred = false
        val r = rig { t -> listOf(inboxRow("m-1", "g-1", 50.0, t.now), inboxRow("m-2", "g-2", 5.0, t.now, sender = "peer-2")) }
        r.store.isBannerDeferred = { deferred }
        r.store.refresh()
        assertEquals("g-1", r.store.current?.megaphoneID)
        r.store.setMenuOpen(true, "g-2")
        assertFalse(r.store.isMenuHeld, "지금 배너가 아닌 id 로 건 붙들기가 걸렸다")
        r.store.setMenuOpen(true, "g-1")
        r.store.dismissCurrent()
        assertFalse(r.store.isMenuHeld, "닫았는데 붙들기가 남았다")
        r.timers.advance(0.5)
        assertEquals("g-2", r.store.current?.megaphoneID)
        r.store.setMenuOpen(false, "g-1")   // 늦게 온 닫힘 알림 — 다음 장에 손대지 않는다
        r.timers.advance(MegaphoneBannerRules.displaySeconds + 0.1)
        assertNull(r.store.current, "다음 장이 1분 뒤에 안 닫혔다 — 붙들기가 샜다")
        // 미룸으로 내리면 풀린다 · reset 도 푼다.
        r.store.presentOwn("내 말", senderName = "나", megaphoneID = "g-own")
        r.timers.advance(0.5)
        r.store.setMenuOpen(true, "g-own")
        assertTrue(r.store.isMenuHeld)
        deferred = true
        r.store.deferralChanged()
        assertFalse(r.store.isMenuHeld, "미룸으로 내렸는데 붙들기가 남았다")
        deferred = false
        r.store.deferralChanged()
        r.store.setMenuOpen(true, "g-own")
        r.store.reset()
        assertFalse(r.store.isMenuHeld, "reset 이 붙들기를 안 풀었다")
    }

    // 없으면: 메뉴를 연 뒤 지금 배너가 다른 장으로 바뀐 채 고르면 다른 사람의 배너가 닫힌다(검토 §12-3).
    @Test
    fun dismissByIDClosesOnlyThatBanner() = runTest {
        val r = rig { t -> listOf(inboxRow("m-1", "g-1", 5.0, t.now)) }
        r.store.refresh()
        r.store.dismiss("g-2")
        assertEquals("g-1", r.store.current?.megaphoneID, "다른 확성기 id 로 지금 배너가 닫혔다")
        r.store.dismiss("g-1")
        assertNull(r.store.current)
    }

    // 없으면: 차단한 사람의 확성기가 앱 줄에 남아 차단 직후 또 뜬다(§3-4).
    @Test
    fun dropSenderRemovesThatPersonOnly() = runTest {
        val r = rig { t ->
            listOf(
                inboxRow("m-1", "g-1", 50.0, t.now, sender = "peer-1"),
                inboxRow("m-2", "g-2", 40.0, t.now, sender = "peer-2"),
                inboxRow("m-3", "g-3", 30.0, t.now, sender = "PEER-1"),
            )
        }
        r.store.refresh()
        assertEquals("g-1", r.store.current?.megaphoneID)
        r.store.dropSender("peer-1")
        assertNull(r.store.current, "떠 있던 그 사람 배너가 안 닫혔다")
        assertEquals(listOf("g-2"), r.store.queue.map { it.megaphoneID }, "그 사람 것(대소문자 무시)만 빠져야 한다")
        assertTrue(r.store.hasSeen("g-3"), "뺀 것을 본 것으로 안 적었다 — 다음 inbox 에 또 선다")
        r.timers.advance(0.5)
        assertEquals("g-2", r.store.current?.megaphoneID, "다른 사람 것이 안 떴다")
    }

    // 없으면: 알림 센터에 남은 확성기 알림을 눌러도 아무 일도 없다 — 지난 목록이 빠지면 글째 신고할 곳이 없다(검토 §12-1).
    @Test
    fun tappedPushReopensSeenMegaphone() = runTest {
        val r = rig()
        val t = r.timers
        r.store.presentFromPush("g-1", senderName = "보낸이", body = "모두 안녕", senderID = "peer-1", createdAt = t.now.addingTimeInterval(-600.0))
        assertEquals("g-1", r.store.current?.megaphoneID)
        r.store.dismissCurrent()
        t.advance(0.5)
        r.store.presentFromPush("g-1", senderName = "보낸이", body = "모두 안녕", senderID = "peer-1", createdAt = t.now.addingTimeInterval(-600.0))
        assertNull(r.store.current, "앱 앞에서 받은 푸시가 본 확성기를 또 띄웠다(지금 규칙 그대로여야 한다)")
        r.store.presentFromPush("g-1", senderName = "보낸이", body = "모두 안녕", senderID = "peer-1", createdAt = t.now.addingTimeInterval(-600.0), reopen = true)
        assertEquals("g-1", r.store.current?.megaphoneID, "알림을 눌렀는데 본 확성기가 안 떴다")
        r.store.dismissCurrent()
        t.advance(0.5)
        r.store.presentFromPush("g-2", senderName = "보낸이", body = "늦은 것", senderID = "peer-1", createdAt = t.now.addingTimeInterval(-3_600.0 * 25), reopen = true)
        assertNull(r.store.current, "24시간 지난 알림이 떴다")
        r.store.isSenderBlocked = { it.equals("peer-9", ignoreCase = true) }
        r.store.presentFromPush("g-3", senderName = "막은이", body = "안녕", senderID = "PEER-9", reopen = true)
        assertNull(r.store.current, "차단한 사람의 확성기가 알림으로 떴다")
        r.h.scope.advanceUntilIdle()
    }

    // §3-1 표 그대로(두 폰 같은 표 — 아이폰 MegaphoneBannerActions 와 같은 값).
    @Test
    fun menuItemsTable() {
        val now = SwiftDate(1_800_000_000.0)
        fun b(id: String = "g-1", sender: String? = "peer-1", own: Boolean = false, message: String? = "m-1") =
            MegaphoneBanner(messageID = message, megaphoneID = id, senderID = sender, senderName = "보낸이", senderAvatarURL = null, body = "모두 안녕", createdAt = now, isOwn = own)
        val both = listOf(MegaphoneBannerAction.report, MegaphoneBannerAction.block)
        assertEquals(both, MegaphoneBannerActions.items(b(), "me-1"), "남의 글은 신고 · 차단 두 줄")
        assertEquals(emptyList(), MegaphoneBannerActions.items(b(own = true), "me-1"), "내 배너(isOwn)에 ··· 가 섰다")
        assertEquals(emptyList(), MegaphoneBannerActions.items(b(sender = "ME-1"), "me-1"), "보낸 사람이 나(대문자)인데 ··· 가 섰다")
        assertEquals(emptyList(), MegaphoneBannerActions.items(b(sender = null), "me-1"), "보낸 사람을 모르는데 ··· 가 섰다")
        assertEquals(emptyList(), MegaphoneBannerActions.items(b(id = "local-abc", own = false), "me-1"), "local- 자리값에 ··· 가 섰다")
        val pushOnly = MegaphoneBannerActions.target(b(message = null), "me-1")
        assertNull(pushOnly?.messageID, "메시지 id 를 모르면 사람 신고로 접혀야 한다")
        assertEquals("peer-1", pushOnly?.senderID)
        // 고르는 순간: 같은 확성기가 떠 있으면 refresh 로 채워진 메시지 id · 다른 장이면 연 값 그대로.
        val opened = MegaphoneBannerActions.target(b(message = null), "me-1")!!
        assertEquals("m-9", MegaphoneBannerActions.resolve(opened, b(message = "m-9")).messageID)
        val other = MegaphoneBannerActions.resolve(opened, b(id = "g-2", sender = "peer-2", message = "m-2"))
        assertEquals("peer-1", other.senderID, "다른 장이 떠 있는데 그 사람을 대상으로 삼았다")
        assertNull(other.messageID)
    }
}
