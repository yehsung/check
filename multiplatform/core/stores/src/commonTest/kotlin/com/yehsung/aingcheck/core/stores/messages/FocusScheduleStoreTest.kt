// 〔판 16 다음 · 미룬 A11 · 대표 #d_tovf0RgIypgx〕 집중 모드 시간 정해 두기 — 계약 feature-survey-1218/deferred/server/A11-focus-schedule-contract.md
// 아이폰 1.0.27 MessagesStore(refreshFocusSchedule · saveFocusSchedule · focusScheduleDetail)와 같은 규칙.
// 없으면: 스위치가 꺼진 서버(not_enabled) · 함수 없는 서버에도 '시간 정해 두기' 줄이 서거나 · 예약으로 켜졌는데 '정한 시간이라 …까지'가 안 뜨거나 ·
// 저장 응답의 집중 값을 안 들여 스위치가 늦게 바뀌거나 · 요일 없음을 서버에 보내거나 · 로그아웃 뒤 앞 사람 예약이 남는다.
package com.yehsung.aingcheck.core.stores.messages

import com.yehsung.aingcheck.core.wire.models.FocusSchedule
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class FocusScheduleStoreTest {
    private class Replies {
        var read: Reply = Reply.Json(OK_ON_BY_SCHEDULE)
        val save = ArrayDeque<Reply>()
        fun route(r: RecordedRequest): Reply? = when {
            r.rpcName == ServerModeFixtures.APP_BOOTSTRAP ->
                Reply.Json(ServerModeFixtures.withServerBundle(ServerModeFixtures.appBootstrap(TestServerMode.group), ServerModeFixtures.FOCUS_BUNDLE))
            r.rpcName == "my_focus_schedule" -> read
            r.rpcName == "set_focus_schedule" -> save.removeFirstOrNull() ?: Reply.Json(OK_ON_BY_SCHEDULE)
            r.method == "GET" && r.path == "/rest/v1/profiles" && r.query.any { it.first == "select" && it.second == "focus_mode" } ->
                Reply.Json("""[{"focus_mode":false}]""")
            else -> null
        }
    }

    private class Rig(val h: StoreHarness, val store: MessagesStore, val replies: Replies) {
        fun saves(): List<RecordedRequest> = h.storeRequests.filter { it.rpcName == "set_focus_schedule" }
        fun reads(): List<RecordedRequest> = h.storeRequests.filter { it.rpcName == "my_focus_schedule" }
    }

    private suspend fun TestScope.rig(): Rig {
        val server = MessagesServer()
        val replies = Replies()
        val h = StoreHarness(this) { r -> replies.route(r) ?: server.route(r) }
        h.serverMode = TestServerMode.group
        h.signIn()
        val store = MessagesStore(h.context, h.storeScope, NaturalKoNameCollation, newLocalID = { "local-1" }, focusSendGate = true)
        store.appDidBecomeActive()
        advanceUntilIdle()
        return Rig(h, store, replies)
    }

    @Test
    fun settingsReadsTheScheduleAndShowsUntilWhenOnBySchedule(): Unit = runTest {
        val r = rig()
        r.store.focusSettingsDidAppear()
        advanceUntilIdle()
        assertEquals(true, r.store.focusScheduleAvailable)
        assertEquals(FocusSchedule(1320, 420, 31, true), r.store.focusSchedule)
        assertEquals(true, r.store.myFocusMode, "서버가 같이 준 집중 값을 들인다")
        assertEquals("평일 22:00 ~ 7:00", FocusScheduleText.summary(r.store.focusSchedule))
        // until 2026-12-19T07:00+09:00 = 1797631200 — 그 전이면 '정한 시간이라 7:00까지', 지나면 null.
        assertEquals("정한 시간이라 7:00까지 켜져 있어요", r.store.focusScheduleDetail(UNTIL - 60))
        assertNull(r.store.focusScheduleDetail(UNTIL + 1), "끝이 지나면 지금 설명으로")
        assertEquals("{}", r.reads().single().bodyText)

        // 기준선: 손으로 켠 집중(by_schedule false)이면 설명은 그대로.
        r.replies.read = Reply.Json("""{"status":"ok","schedule":{"start_min":1320,"end_min":420,"days":31,"enabled":true},"focus_mode":true,"by_schedule":false,"until":null}""")
        r.store.focusSettingsDidAppear()
        advanceUntilIdle()
        assertNull(r.store.focusScheduleDetail(UNTIL - 60))
    }

    @Test
    fun switchOffOrMissingFunctionHidesTheRowButFailureKeepsIt(): Unit = runTest {
        for (reply in listOf(Reply.Json("""{"status":"not_enabled"}"""), Reply.missingFunction, Reply.Json("""{"status":"unauthorized"}"""))) {
            val r = rig()
            r.replies.read = reply
            r.store.focusSettingsDidAppear()
            advanceUntilIdle()
            assertEquals(false, r.store.focusScheduleAvailable, "$reply")
            assertNull(r.store.focusSchedule)
        }
        // 망 실패는 값을 바꾸지 않는다(줄을 세우지도 숨기지도 않음).
        val r = rig()
        r.store.focusSettingsDidAppear()
        advanceUntilIdle()
        assertEquals(true, r.store.focusScheduleAvailable)
        r.replies.read = Reply.serverDown
        r.store.focusSettingsDidAppear()
        advanceUntilIdle()
        assertEquals(true, r.store.focusScheduleAvailable, "실패는 숨김이 아니다")
        assertEquals(FocusSchedule(1320, 420, 31, true), r.store.focusSchedule)
    }

    @Test
    fun saveSendsKoreanMinutesAndAdoptsTheVerdict(): Unit = runTest {
        val r = rig()
        r.store.focusSettingsDidAppear()
        advanceUntilIdle()
        // 요일 없음 · 시작 = 끝은 보내지 않는다.
        assertFalse(r.store.saveFocusSchedule(FocusSchedule(1320, 420, 0, true)))
        assertEquals(FocusScheduleText.noDays, r.store.focusScheduleNotice)
        assertFalse(r.store.saveFocusSchedule(FocusSchedule(600, 600, 31, true)))
        assertEquals(FocusScheduleText.invalid, r.store.focusScheduleNotice)
        assertEquals(0, r.saves().size)

        r.replies.save += Reply.Json("""{"status":"ok","schedule":{"start_min":60,"end_min":120,"days":96,"enabled":true},"focus_mode":false,"by_schedule":false}""")
        assertTrue(r.store.saveFocusSchedule(FocusSchedule(60, 120, 96, true)))
        assertEquals("""{"p_start_min":60,"p_end_min":120,"p_days":96,"p_enabled":true}""", r.saves().last().bodyText)
        assertNull(r.store.focusScheduleNotice)
        assertEquals("주말 1:00 ~ 2:00", FocusScheduleText.summary(r.store.focusSchedule))
        assertEquals(false, r.store.myFocusMode, "저장 응답의 집중 값을 곧바로 들인다")

        // 끄기 = enabled false(값은 남김) → 줄 값 '꺼짐'.
        r.replies.save += Reply.Json("""{"status":"ok","schedule":{"start_min":60,"end_min":120,"days":96,"enabled":false},"focus_mode":false}""")
        assertTrue(r.store.saveFocusSchedule(FocusSchedule(60, 120, 96, false)))
        assertEquals(""""p_enabled":false""", Regex(""""p_enabled":(true|false)""").find(r.saves().last().bodyText)?.value)
        assertEquals(FocusScheduleText.off, FocusScheduleText.summary(r.store.focusSchedule))

        // 서버 invalid · 실패 · not_enabled.
        r.replies.save += Reply.Json("""{"status":"invalid","field":"p_days"}""")
        assertFalse(r.store.saveFocusSchedule(FocusSchedule(60, 120, 1, true)))
        assertEquals(FocusScheduleText.noDays, r.store.focusScheduleNotice)
        r.replies.save += Reply.serverDown
        assertFalse(r.store.saveFocusSchedule(FocusSchedule(60, 120, 1, true)))
        assertEquals(FocusScheduleText.saveFailed, r.store.focusScheduleNotice)
        r.store.focusScheduleDidDisappear()
        assertNull(r.store.focusScheduleNotice)
        r.replies.save += Reply.Json("""{"status":"not_enabled"}""")
        assertTrue(r.store.saveFocusSchedule(FocusSchedule(60, 120, 1, true)), "스위치가 내려가면 화면을 닫는다")
        assertEquals(false, r.store.focusScheduleAvailable)
    }

    /** 〔판 20 · 전체 점검 12-23〕 [저장]을 누르고 화면이 사라져도 저장은 끝까지 간다. */
    @Test
    fun leavingTheScreenDoesNotLoseTheSave(): Unit = runTest {
        val r = rig()
        r.store.focusSettingsDidAppear()
        advanceUntilIdle()
        val answer = CompletableDeferred<Unit>()
        r.replies.save += Reply.Gate(answer, Reply.Json("""{"status":"ok","schedule":{"start_min":60,"end_min":120,"days":96,"enabled":true},"focus_mode":false,"by_schedule":false}"""))
        val screen = launch { r.store.saveFocusSchedule(FocusSchedule(60, 120, 96, true)) }
        runCurrent()
        assertTrue(r.store.isSavingFocusSchedule, "기준선: 저장이 도는 중이다")
        screen.cancel()
        runCurrent()
        answer.complete(Unit)
        advanceUntilIdle()
        assertEquals(1, r.saves().size)
        assertEquals(FocusSchedule(60, 120, 96, true), r.store.focusSchedule)
        assertFalse(r.store.isSavingFocusSchedule)
    }

    @Test
    fun realtimeFocusUpdateRereadsAndSignOutForgets(): Unit = runTest {
        val r = rig()
        r.store.focusSettingsDidAppear()
        advanceUntilIdle()
        val before = r.reads().size
        r.store.realtimeFocusUpdate()
        advanceUntilIdle()
        assertEquals(before + 1, r.reads().size, "focus_update 를 받으면 예약을 다시 읽는다")
        r.store.reset()
        assertNull(r.store.focusScheduleAvailable)
        assertNull(r.store.focusSchedule)
        assertNull(r.store.focusScheduleDetail(UNTIL - 60))
    }

    private companion object {
        const val UNTIL = 1797631200.0
        const val OK_ON_BY_SCHEDULE =
            """{"status":"ok","schedule":{"start_min":1320,"end_min":420,"days":31,"enabled":true},"focus_mode":true,"by_schedule":true,""" +
                """"until":"2026-12-19T07:00:00+09:00","server_now":"2026-12-18T23:10:00+09:00"}"""
    }
}
