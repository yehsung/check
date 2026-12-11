// 〔판 14 · 아이폰 1.0.25 fc97437a V1025WorkStartStateTests 와 같은 시험 목록 · 대표 12-11 #82D48453 "근무시작 버튼을 눌러도 근무시작 상태로 표시가 바로 안바뀌어"〕
// 안드로이드는 시작 뒤 새로고침이 끝나야(약 1~2초 — 단추 스피너 동안 [근무 시작] 그대로) 카드가 바뀌었다. 이제 누르는 즉시 카드 · 단추가 바뀌고,
// 서버가 실패 · 거절하면 되돌아가며, 서버가 받기 전에 떠난 새로고침이 누르기 전 값을 싣고 와도 뒤집히지 않는다.
// 이 시험은 화면이 읽는 값(isMyWorkOpen · myCard · myWorkOrigin · isWorkBusy · workNotice)만 잰다 — 고치기 전 코드에도 그대로 돈다.
package com.yehsung.aingcheck.feature.phone.work

import com.yehsung.aingcheck.core.stores.now.NowText
import com.yehsung.aingcheck.core.stores.now.NowWorkOrigin
import com.yehsung.aingcheck.feature.phone.PhoneHarness
import com.yehsung.aingcheck.feature.phone.Reply
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class PhoneWorkPressShowsAtOnceTest {
    /** `my_work_state` 를 잡아 둘 문(앞에서부터 하나씩 — 비면 바로 답한다). 잡힌 답은 **요청을 받은 때의** 서버 값이다(늦게 도착하는 낡은 값). */
    private val holds = ArrayDeque<CompletableDeferred<Unit>>()

    private fun TestScope.groupRig(server: PhoneGroupWorkServer): PhoneHarness {
        val h = PhoneHarness(this) { r ->
            val reply = server.route(r)
            if (r.rpcName == "my_work_state" && reply != null && holds.isNotEmpty()) Reply.Gate(holds.removeFirst(), reply) else reply
        }
        h.serverMode = com.yehsung.aingcheck.testkit.mock.TestServerMode.group
        h.signIn()
        h.app.now.refresh()
        advanceUntilIdle()
        h.markRequests()
        return h
    }

    private fun TestScope.legacyRig(server: PhoneWorkServer): PhoneHarness {
        val h = PhoneHarness(this) { server.route(it) }
        h.signIn()
        h.app.now.refresh()
        advanceUntilIdle()
        h.markRequests()
        return h
    }

    private fun PhoneHarness.card() = assertNotNull(app.now.myCard(clock.now()), "내 카드")

    // ① 그룹원 시작: 서버 답 전에 '근무 중' · [근무 끝내기](스피너) · 오늘 누적이 누른 때부터 이어 센다 · 답 뒤에도 같은 글.
    @Test
    fun groupStartFlipsBeforeTheServerAnswers() = runTest {
        val server = PhoneGroupWorkServer().apply { hasGroup = true; working = false }
        val gate = CompletableDeferred<Unit>()
        server.start = Reply.Gate(gate, server.start)
        val h = groupRig(server)
        val before = h.card()
        assertFalse(before.isWorking)
        val job = launch { h.app.work.clockIn() }
        runCurrent()
        assertTrue(h.app.work.isMyWorkOpen, "누르는 즉시 단추가 [근무 끝내기]")
        assertTrue(h.app.now.isWorkBusy, "서버 답까지 단추는 스피너(눌리지 않음)")
        assertTrue(h.card().isWorking, "누르는 즉시 카드 '근무 중'")
        assertEquals(NowWorkOrigin.phone, h.app.work.myWorkOrigin, "서버 값이 와서 그릴 글과 같다('폰에서 근무 중')")
        h.clockShift += 90.0
        assertEquals(before.todaySeconds + 90, h.card().todaySeconds, "오늘 누적은 누른 때부터 이어 센다")
        server.working = true
        gate.complete(Unit)
        advanceUntilIdle()
        job.join()
        assertTrue(h.app.work.isMyWorkOpen)
        assertTrue(h.card().isWorking)
        assertFalse(h.app.now.isWorkBusy)
        assertEquals(NowText.workStarted, h.app.now.workNotice)
        assertEquals(NowWorkOrigin.phone, h.app.work.myWorkOrigin)
    }

    // ② 서버가 받기 전에 떠난 새로고침이 누르기 전 값(근무 안 함)을 늦게 싣고 와도 뒤집히지 않는다 · 받은 뒤 새로고침이 서버 값을 세운다.
    @Test
    fun aStaleRefreshLandingLateDoesNotFlipTheCardBack() = runTest {
        val server = PhoneGroupWorkServer().apply { hasGroup = true; working = false }
        val h = groupRig(server)
        val stale = CompletableDeferred<Unit>()
        val fresh = CompletableDeferred<Unit>()
        holds += stale
        holds += fresh
        h.app.now.refresh() // 누르기 전에 떠난 새로고침 — 내 근무 답이 잡혀 있다(근무 안 함).
        runCurrent()
        val job = launch { h.app.work.clockIn() }
        runCurrent()
        server.working = true // 서버가 시작을 받았다.
        runCurrent()
        stale.complete(Unit) // 낡은 답(근무 안 함)이 이제 도착한다.
        runCurrent()
        assertTrue(h.app.work.isMyWorkOpen, "낡은 현황이 꽂혀도 [근무 끝내기] 그대로")
        assertTrue(h.card().isWorking, "낡은 현황이 꽂혀도 카드 '근무 중' 그대로")
        fresh.complete(Unit)
        advanceUntilIdle()
        job.join()
        assertTrue(h.app.work.isMyWorkOpen)
        assertTrue(h.card().isWorking, "받은 뒤 새로고침 — 서버 값(근무 중)")
        assertFalse(h.app.now.isWorkBusy)
    }

    // ③ 그룹원 끝내기(확인 뒤): 서버 답 전에 '근무 안 함' · [근무 시작] — 오늘 누적은 누른 때에서 멈춘다.
    @Test
    fun groupStopFlipsBeforeTheServerAnswersAndFreezesToday() = runTest {
        val server = PhoneGroupWorkServer().apply { hasGroup = true; working = true }
        val gate = CompletableDeferred<Unit>()
        server.stop = Reply.Gate(gate, server.stop)
        val h = groupRig(server)
        assertTrue(h.app.work.isMyWorkOpen)
        val atPress = h.card().todaySeconds
        val job = launch { h.app.work.clockOut() }
        runCurrent()
        assertFalse(h.app.work.isMyWorkOpen, "누르는 즉시 단추가 [근무 시작]")
        assertFalse(h.card().isWorking, "누르는 즉시 카드 '근무 안 함'")
        h.clockShift += 120.0
        assertEquals(atPress, h.card().todaySeconds, "오늘 누적은 누른 때에서 멈춘다")
        server.working = false
        gate.complete(Unit)
        advanceUntilIdle()
        job.join()
        assertFalse(h.app.work.isMyWorkOpen)
        assertFalse(h.card().isWorking)
        assertEquals(NowText.workStopped, h.app.now.workNotice)
    }

    // ④ 시작이 망 끊김으로 실패: 누른 동안 '근무 중'이었다가 되돌아가고 안내 한 줄.
    @Test
    fun startNetworkFailureRevertsWithANotice() = runTest {
        val server = PhoneGroupWorkServer().apply { hasGroup = true; working = false }
        val gate = CompletableDeferred<Unit>()
        server.start = Reply.Gate(gate, Reply.Offline)
        val h = groupRig(server)
        val job = launch { h.app.work.clockIn() }
        runCurrent()
        assertTrue(h.app.work.isMyWorkOpen, "누른 동안은 '근무 중'")
        gate.complete(Unit)
        advanceUntilIdle()
        job.join()
        assertFalse(h.app.work.isMyWorkOpen, "실패 — 누르기 전으로")
        assertFalse(h.card().isWorking)
        assertNotNull(h.app.now.workNotice, "안내 한 줄")
    }

    // ⑤ 시작을 서버가 거절(그룹 없음 · 모르는 답): 되돌리고 그 안내.
    @Test
    fun startRefusalReverts() = runTest {
        for ((reply, notice) in listOf(
            Reply.Json("""{"status":"no_team"}""") to NowText.workNeeds(true),
            Reply.Json("""{"status":"strange"}""") to NowText.startFailed,
        )) {
            val server = PhoneGroupWorkServer().apply { hasGroup = true; working = false; start = reply }
            val h = groupRig(server)
            h.app.work.clockIn()
            advanceUntilIdle()
            assertFalse(h.app.work.isMyWorkOpen, "거절 — 누르기 전으로")
            assertFalse(h.card().isWorking)
            assertTrue(h.app.now.workNotice == notice || h.app.now.workNotice == NowText.workNeeds(false), "${h.app.now.workNotice}")
        }
    }

    // ⑥ 끝내기가 실패 · 세션이 바뀐(mismatch) 답: 누른 동안 '근무 안 함'이었다가 근무 중으로 되돌아가고 안내 한 줄.
    @Test
    fun stopFailureAndMismatchRevert() = runTest {
        for ((reply, notice) in listOf(Reply.Offline to null, Reply.Json("""{"status":"mismatch"}""") to NowText.workChanged)) {
            val server = PhoneGroupWorkServer().apply { hasGroup = true; working = true }
            val gate = CompletableDeferred<Unit>()
            server.stop = Reply.Gate(gate, reply)
            val h = groupRig(server)
            val job = launch { h.app.work.clockOut() }
            runCurrent()
            assertFalse(h.app.work.isMyWorkOpen, "누른 동안은 '근무 안 함'")
            gate.complete(Unit)
            advanceUntilIdle()
            job.join()
            assertTrue(h.app.work.isMyWorkOpen, "되돌림 — 근무 중")
            assertTrue(h.card().isWorking)
            if (notice != null) assertEquals(notice, h.app.now.workNotice) else assertNotNull(h.app.now.workNotice)
        }
    }

    // ⑦ 개인(그룹 없음 · group 모드)도 같다.
    @Test
    fun personalStartFlipsImmediately() = runTest {
        val server = PhoneGroupWorkServer().apply { hasGroup = false; working = false }
        val gate = CompletableDeferred<Unit>()
        server.start = Reply.Gate(gate, server.start)
        val h = groupRig(server)
        val job = launch { h.app.work.clockIn() }
        runCurrent()
        assertTrue(h.app.work.isMyWorkOpen)
        assertTrue(h.card().isWorking)
        server.working = true
        gate.complete(Unit)
        advanceUntilIdle()
        job.join()
        assertTrue(h.card().isWorking)
    }

    // ⑧ legacy 팀원 시작: 서버 답 전에 '근무 중'(폰에서) · 답 뒤 팀 상태를 다시 읽어 서버 값으로.
    @Test
    fun legacyStartFlipsImmediately() = runTest {
        val server = PhoneWorkServer().apply { meWorking = false }
        val gate = CompletableDeferred<Unit>()
        server.start = Reply.Gate(gate, server.start)
        val h = legacyRig(server)
        assertFalse(h.app.work.isMyWorkOpen)
        val job = launch { h.app.work.clockIn() }
        runCurrent()
        assertTrue(h.app.work.isMyWorkOpen, "누르는 즉시 [근무 끝내기]")
        assertTrue(h.card().isWorking)
        assertEquals(NowWorkOrigin.phone, h.app.work.myWorkOrigin)
        server.meWorking = true
        gate.complete(Unit)
        advanceUntilIdle()
        job.join()
        assertTrue(h.app.work.isMyWorkOpen)
        assertTrue(h.card().isWorking)
    }

    // ⑨ legacy 끝내기: 서버 답 전에 '근무 안 함' · 답 뒤 그대로.
    @Test
    fun legacyStopFlipsImmediately() = runTest {
        val server = PhoneWorkServer().apply { meWorking = true }
        val gate = CompletableDeferred<Unit>()
        server.stop = Reply.Gate(gate, server.stop)
        val h = legacyRig(server)
        assertTrue(h.app.work.isMyWorkOpen)
        val job = launch { h.app.work.clockOut() }
        runCurrent()
        assertFalse(h.app.work.isMyWorkOpen, "누르는 즉시 [근무 시작]")
        assertFalse(h.card().isWorking)
        server.meWorking = false
        gate.complete(Unit)
        advanceUntilIdle()
        job.join()
        assertFalse(h.app.work.isMyWorkOpen)
        assertFalse(h.card().isWorking)
    }
}
