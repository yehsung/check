// 〔판 14 · 아이폰 1.0.25 fc97437a V1025WorkStartStateTests 와 같은 시험 목록 · 대표 12-11 #82D48453 "근무시작 버튼을 눌러도 근무시작 상태로 표시가 바로 안바뀌어"〕
// 안드로이드는 시작 뒤 새로고침이 끝나야(약 1~2초 — 단추 스피너 동안 [근무 시작] 그대로) 카드가 바뀌었다. 이제 누르는 즉시 카드 · 단추가 바뀌고,
// 서버가 실패 · 거절하면 되돌아가며, 서버가 받기 전에 떠난 새로고침이 누르기 전 값을 싣고 와도 뒤집히지 않는다.
// 이 시험은 화면이 읽는 값(isMyWorkOpen · myCard · myWorkOrigin · isWorkBusy · workNotice)만 잰다 — 고치기 전 코드에도 그대로 돈다.
package com.yehsung.aingcheck.feature.phone.work

import com.yehsung.aingcheck.core.stores.now.NowText
import com.yehsung.aingcheck.core.stores.now.NowWorkOrigin
import com.yehsung.aingcheck.core.wire.SupabaseSession
import com.yehsung.aingcheck.feature.phone.PhoneHarness
import com.yehsung.aingcheck.feature.phone.Reply
import com.yehsung.aingcheck.feature.phone.widget.WidgetSnapshotCodec
import kotlin.test.assertNull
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

    // ---- 〔판 20 · 전체 점검 12-23〕 누르고 바로 다른 탭으로 간다 = 부른 작업(화면 범위)이 답 전에 거둬진다. 고치기 전에는 왕복이 끊기고 누른 기록만
    //      영영 남았다(화면 '근무 중' · 서버에는 근무 없음).

    // ⑩ 시작: 화면을 떠나도 요청이 끝까지 가고 답을 반영한다.
    @Test
    fun leavingTheScreenDoesNotCutAStart() = runTest {
        val server = PhoneGroupWorkServer().apply { hasGroup = true; working = false }
        val gate = CompletableDeferred<Unit>()
        server.start = Reply.Gate(gate, server.start)
        val h = groupRig(server)
        val job = launch { h.app.work.clockIn() }
        runCurrent()
        job.cancel()
        runCurrent()
        assertTrue(h.app.now.isWorkBusy, "떠나도 왕복은 돈다(단추는 답까지 잠김)")
        server.working = true
        gate.complete(Unit)
        advanceUntilIdle()
        assertFalse(h.app.now.isWorkBusy)
        assertTrue(h.app.work.isMyWorkOpen)
        assertEquals(NowText.workStarted, h.app.now.workNotice, "서버 답을 받아 반영했다")
        assertEquals(null, h.app.now.pendingWork, "누른 기록은 서버 값으로 바뀌어 걷혔다")
    }

    // ⑪ 시작을 누르고 떠난 뒤 실패: 돌아오면 서버 상태(근무 안 함) + 까닭 한 줄. 새로고침해도 같다.
    @Test
    fun aStartThatFailsAfterLeavingShowsTheServerState() = runTest {
        val server = PhoneGroupWorkServer().apply { hasGroup = true; working = false }
        val gate = CompletableDeferred<Unit>()
        server.start = Reply.Gate(gate, Reply.Offline)
        val h = groupRig(server)
        val job = launch { h.app.work.clockIn() }
        runCurrent()
        job.cancel()
        runCurrent()
        gate.complete(Unit)
        advanceUntilIdle()
        assertFalse(h.app.work.isMyWorkOpen, "서버에 근무가 없으면 화면도 근무 안 함")
        assertFalse(h.card().isWorking)
        assertNotNull(h.app.now.workNotice, "까닭 한 줄")
        h.app.now.refresh()
        advanceUntilIdle()
        assertFalse(h.app.work.isMyWorkOpen, "새로고침해도 서버 값")
    }

    // ⑫ 종료: 떠나도 끝까지 간다 · 실패하면 다시 근무 중 + 까닭 한 줄.
    @Test
    fun leavingTheScreenDoesNotCutAStop() = runTest {
        for (fails in listOf(false, true)) {
            val server = PhoneGroupWorkServer().apply { hasGroup = true; working = true }
            val gate = CompletableDeferred<Unit>()
            server.stop = Reply.Gate(gate, if (fails) Reply.Offline else server.stop)
            val h = groupRig(server)
            val job = launch { h.app.work.clockOut() }
            runCurrent()
            job.cancel()
            runCurrent()
            assertTrue(h.app.now.isWorkBusy, "떠나도 왕복은 돈다")
            if (!fails) server.working = false
            gate.complete(Unit)
            advanceUntilIdle()
            assertFalse(h.app.now.isWorkBusy)
            assertEquals(fails, h.app.work.isMyWorkOpen, "화면 = 서버(실패=$fails)")
            assertEquals(fails, h.card().isWorking)
            if (fails) assertNotNull(h.app.now.workNotice) else assertEquals(NowText.workStopped, h.app.now.workNotice)
        }
    }

    // ⑭ 〔12-23 · 맥에서 나온 빈틈과 같은 것〕 시작 답을 기다리는 사이 로그인이 풀리고 다른 사람이 들어왔다. 늦게 온 '이미 다른 곳에서 근무 중'이
    //    다음 사람의 근무를 열지도, 다음 사람이 누른 것을 풀지도 않는다. 앞 사람의 요청은 앞 사람의 토큰으로 이미 나갔다(기록은 서버에 남는다).
    @Test
    fun aLateStartAnswerNeverTouchesTheNextPersonsWork() = runTest {
        val server = PhoneGroupWorkServer()
        val mine = CompletableDeferred<Unit>()
        val theirs = CompletableDeferred<Unit>()
        server.start = Reply.Gate(mine, Reply.Json("""{"status":"already_working","session":{"id":"S-MINE","started_at":"2026-09-17T01:20:00Z","origin":"mac"}}"""))
        val h = groupRig(server)
        launch { h.app.work.clockIn() }
        runCurrent()
        h.nextPersonSignsIn()
        assertEquals(1, h.server.requests.count { it.rpcName == "work_phone_start" }, "들어오기만 했는데 근무를 열었다")
        assertFalse(h.app.work.isMyWorkOpen, "앞 사람이 누른 '근무 중'이 남았다")

        server.start = Reply.Gate(theirs, Reply.Json("""{"status":"ok","session":{"id":"S-THEIRS","started_at":"2026-09-17T05:05:00Z","origin":"phone"},"check_after_seconds":9000}"""))
        // 다음 사람의 근무를 서버가 답하기 전에는 눌러도 안 나간다. 답이 온 뒤부터 눌린다.
        launch { h.app.work.clockIn() }
        runCurrent()
        assertFalse(h.app.now.isWorkBusy, "다음 사람의 근무를 모르는 채 시작이 나갔다")
        launch { h.app.now.refresh() }
        runCurrent()
        launch { h.app.work.clockIn() }
        runCurrent()
        assertTrue(h.app.now.isWorkBusy, "기준선: 다음 사람의 시작이 도는 중이다")
        mine.complete(Unit)
        runCurrent()
        assertTrue(h.app.now.isWorkBusy, "앞 사람의 늦은 답이 다음 사람의 단추를 풀었다")
        assertTrue(h.app.work.isMyWorkOpen, "앞 사람의 늦은 답이 다음 사람이 누른 것을 걷었다")
        assertNull(h.app.now.phoneSession, "앞 사람의 근무가 다음 사람에게 붙었다")
        assertNull(h.app.now.workNotice)

        server.working = true
        theirs.complete(Unit)
        advanceUntilIdle()
        assertEquals("s-theirs", h.app.now.phoneSession?.id)
        val tokens = h.server.requests.filter { it.rpcName == "work_phone_start" }.map { r -> r.headers.entries.first { it.key.equals("Authorization", ignoreCase = true) }.value.single() }
        assertEquals(listOf(false, true), tokens.map { it == "Bearer tok-next" }, "시작은 누른 사람의 토큰으로 한 번씩만")
    }

    // ⑮ 〔12-23〕 [근무도 끝내고 로그아웃]: 종료 답을 기다리는 사이 다른 사람이 들어왔다. 종료는 앞 사람의 토큰으로 한 번뿐이고, 이어서 로그아웃하지 않는다.
    @Test
    fun endingWorkBeforeSignOutNeverSignsOutTheNextPerson() = runTest {
        for (switched in listOf(false, true)) {
            val server = PhoneGroupWorkServer().apply { working = true }
            val gate = CompletableDeferred<Unit>()
            server.stop = Reply.Gate(gate, server.stop)
            val h = groupRig(server)
            var goesOn: Boolean? = null
            launch { goesOn = h.app.work.clockOutBeforeSignOut() }
            runCurrent()
            server.working = false
            if (switched) h.nextPersonSignsIn()
            gate.complete(Unit)
            advanceUntilIdle()
            assertEquals(!switched, goesOn, "로그인이 바뀜=$switched")
            assertEquals(1, h.server.requests.count { it.rpcName == "work_phone_stop" })
            assertTrue(h.app.session.isSignedIn)
        }
    }

    private fun PhoneHarness.nextPersonSignsIn() {
        app.session.expireSession()
        scope.runCurrent()
        app.session.adoptSignedInSession(SupabaseSession("tok-next", "ref-next", "user-next"), "next@example.invalid")
        scope.runCurrent()
        assertEquals("user-next", app.session.userID, "시험 조립: 다음 사람이 들어왔다")
    }

    // ⑬ 서버는 시작을 받았는데 답만 잃었다: 실패로 되돌린 채 두지 않고 다시 읽어 '근무 중' — 틀린 실패 안내도 숨는다.
    @Test
    fun aLostAnswerIsReadBackFromTheServer() = runTest {
        val server = PhoneGroupWorkServer().apply { hasGroup = true; working = false }
        val gate = CompletableDeferred<Unit>()
        server.start = Reply.Gate(gate, Reply.Offline)
        val h = groupRig(server)
        val job = launch { h.app.work.clockIn() }
        runCurrent()
        server.working = true
        gate.complete(Unit)
        advanceUntilIdle()
        job.join()
        assertTrue(h.app.work.isMyWorkOpen, "서버가 받아 둔 근무가 보인다")
        assertEquals(null, h.app.now.workNotice, "'시작하지 못했어요'가 남지 않는다")
    }

    // ⑧ 〔판 23〕 위젯은 서버가 받은 근무만 싣는다. 답을 기다리는 사이 다른 일(할 일 체크 · 캐릭터 표)로 스냅숏을 써도 누르기 전 값이다 — 실패한 채
    //    앱을 나가면 위젯만 '근무 중'(끝내기는 '근무 안 함')으로 남았다. 기준선: 같은 순간 화면의 카드는 누른 대로다.
    @Test
    fun theWidgetDoesNotCarryAnUnansweredPress() = runTest {
        for (starting in listOf(true, false)) {
            val server = PhoneGroupWorkServer().apply { hasGroup = true; working = !starting }
            val gate = CompletableDeferred<Unit>()
            if (starting) server.start = Reply.Gate(gate, Reply.Offline) else server.stop = Reply.Gate(gate, Reply.Offline)
            val h = groupRig(server)
            assertEquals(!starting, h.widgetWorking(), "준비")
            val job = launch { if (starting) h.app.work.clockIn() else h.app.work.clockOut() }
            runCurrent()
            assertEquals(starting, h.card().isWorking, "화면은 누른 대로")
            h.clockShift += 5.0
            h.app.widgetSink.writeAfterDirectoryChange()
            assertEquals(!starting, h.widgetWorking(), "시작=$starting — 답도 없는데 위젯이 누른 대로 바뀌었다")
            val reread = CompletableDeferred<Unit>()
            holds += reread // 실패 뒤의 새로고침 답은 오지 않는다(앱이 뒤로 갔다)
            gate.complete(Unit)
            runCurrent()
            assertEquals(!starting, h.card().isWorking, "준비: 실패해 되돌아갔다")
            assertEquals(!starting, h.widgetWorking(), "시작=$starting — 실패했는데 위젯만 누른 대로 남았다")
            server.working = h.widgetWorking() // 매달린 새로고침을 풀어 시험을 끝낸다
            holds.clear()
            reread.complete(Unit)
            advanceUntilIdle()
            job.join()
        }
    }

    // ⑨ 서버가 받으면 뒤따르는 새로고침을 기다리지 않고 위젯이 바뀌고 바로 새로 그린다(누르고 곧바로 홈으로 나가도 맞게).
    @Test
    fun theWidgetChangesAsSoonAsTheServerAccepts() = runTest {
        for (starting in listOf(true, false)) {
            val server = PhoneGroupWorkServer().apply { hasGroup = true; working = !starting }
            val h = groupRig(server)
            val reloads = h.widgetReloads
            val reread = CompletableDeferred<Unit>()
            holds += reread // 받은 뒤의 새로고침은 아직 답이 없다
            val job = launch { if (starting) h.app.work.clockIn() else h.app.work.clockOut() }
            runCurrent()
            assertEquals(starting, h.widgetWorking(), "시작=$starting — 서버가 받았는데 위젯은 새로고침을 기다린다")
            assertTrue(h.widgetReloads > reloads, "시작=$starting — 위젯을 새로 그리지 않았다")
            server.working = h.widgetWorking() // 매달린 새로고침을 풀어 시험을 끝낸다
            holds.clear()
            reread.complete(Unit)
            advanceUntilIdle()
            job.join()
        }
    }

    private fun PhoneHarness.widgetWorking(): Boolean =
        assertNotNull(assertNotNull(WidgetSnapshotCodec.decode(assertNotNull(widgetFile.bytes, "스냅숏 파일"))).me, "위젯의 내 카드").working
}
