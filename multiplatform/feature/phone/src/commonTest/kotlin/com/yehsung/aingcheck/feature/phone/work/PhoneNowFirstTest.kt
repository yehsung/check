// 〔판 22 · 대표 #d_k4xs0wi71Lmo "마지막 값을 먼저 보이기"〕 켜자마자 마지막에 본 '지금'을 보이고, 서버가 답하면 새 값으로 바뀐다(아이폰 V1032NowFirstTests 와 같은 계약).
//
// 지키는 것(코드보다 먼저 쓴 시험)
//  ① 다른 계정의 값은 한 순간도 안 보인다(읽을 때 사람 id · 로그아웃이면 파일 자체가 없음).
//  ② 서버가 이번 실행에서 내 근무를 답하기 전에는 근무가 시작도 종료도 안 된다 — 화면이 아니라 clockIn · clockOut 안에서 막는다.
//  ③ 어제 값을 오늘 것처럼 보이지 않는다(자정 · 월요일 0시 앞뒤).
//  ④ 저장한 값은 화면만 읽는다 — 서버 값 자리(membership · teamMembers · teamFetchedAt · myWork)에 안 들어간다. 물음의 수도 그대로다.
package com.yehsung.aingcheck.feature.phone.work

import kotlinx.coroutines.launch
import com.yehsung.aingcheck.core.session.SessionPhase
import com.yehsung.aingcheck.core.session.SessionPrefsKeys
import com.yehsung.aingcheck.core.session.SessionVaultKeys
import com.yehsung.aingcheck.core.stores.now.NowLastSeen
import com.yehsung.aingcheck.core.stores.now.NowLastSeenCodec
import com.yehsung.aingcheck.core.stores.now.NowLastSeenRules
import com.yehsung.aingcheck.core.stores.now.NowSavedArea
import com.yehsung.aingcheck.core.stores.now.NowWorkLook
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.SwiftISO8601
import com.yehsung.aingcheck.feature.phone.MemoryLastSeen
import com.yehsung.aingcheck.feature.phone.PhoneHarness
import com.yehsung.aingcheck.feature.phone.Reply
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class PhoneNowFirstTest {
    private fun at(iso: String): SwiftDate = SwiftISO8601.parse(iso)!!

    /** 하네스 시계 = 2026-09-17(목) 14:05 KST(05:05Z). 기본은 12분 전에 저장. */
    private fun saved(
        userID: String = PhoneHarness.ME,
        at: SwiftDate = at("2026-09-17T04:53:00Z"),
        working: Boolean = false,
        layout: String = NowLastSeen.GROUP,
        groupID: String = "team-1",
        goalCaption: String? = null,
    ) = NowLastSeen(
        userID = userID, savedAt = at.timeIntervalSince1970, layout = layout,
        work = NowLastSeen.Work(
            working = working, stale = false, sessionStartedAt = if (working) at.timeIntervalSince1970 - 600 else null,
            todaySeconds = 1234, weekSeconds = 25_200, goalHours = 40, hasGoal = true, goalCaption = goalCaption, canEditGoal = true, origin = "phone",
        ),
        group = if (layout == NowLastSeen.GROUP) {
            NowLastSeen.Group(
                id = groupID, name = "지난번 그룹", photoPath = null, visibility = "public", memberCount = 12, adminManaged = false, averageSeconds = 3600,
                showsInvite = true, showsChat = true, workingCount = 5, faces = emptyList(), boardAt = at.timeIntervalSince1970,
            )
        } else null,
    )

    private class Held(var route: (RecordedRequest) -> Reply?)

    private fun TestScope.harness(seed: NowLastSeen?, server: PhoneGroupWorkServer = PhoneGroupWorkServer().apply { hasGroup = true }, held: Held? = null): PhoneHarness {
        val file = MemoryLastSeen(seed?.let(NowLastSeenCodec::encode))
        val h = PhoneHarness(
            this, lastSeen = file,
            // 앱을 만들 때 읽는다 — 지난 실행이 적어 둔 사람 id 가 먼저 있어야 한다.
            initialPrefs = mapOf(SessionPrefsKeys.userID to PhoneHarness.ME),
        ) { r -> held?.route?.invoke(r) ?: server.route(r) }
        h.serverMode = TestServerMode.group
        return h
    }

    // ---------------------------------------------------------------- ① 다른 계정의 값

    @Test
    fun anotherPersonsValueIsNeverShown() = runTest {
        val h = harness(saved(userID = "u-other"))
        val now = h.app.now
        assertNull(now.lastSeen, "다른 사람의 값을 읽었다")
        assertFalse(now.showsLaunchLook, "다른 사람의 '지금'으로 첫 화면을 그린다")
        val look = assertNotNull(now.workLook(h.now()))
        assertFalse(look.knowsNumbers || look.knowsState, "다른 사람의 숫자가 보인다")
        assertTrue(assertIs<NowSavedArea.Group>(now.savedArea(h.now())).look.isPlaceholder, "다른 사람의 그룹이 보인다")
    }

    @Test
    fun signingOutRemovesTheFileAndTheNextPersonSeesNothingOfIt() = runTest {
        val h = harness(saved())
        assertNotNull(h.app.now.lastSeen, "전제: 내 값이 있다")
        h.signIn()
        h.app.session.signOut()
        advanceUntilIdle()
        assertNull(h.lastSeen!!.text, "로그아웃했는데 파일이 남았다")
        assertNull(h.app.now.lastSeen)
        assertFalse(h.app.now.showsLaunchLook)
        h.app.now.appDidEnterBackground()
        assertNull(h.lastSeen.text, "로그아웃 뒤에 앞 사람 값을 다시 썼다")
        // 다음 사람이 들어온 순간(서버가 답하기 전).
        h.tokenReply = Reply.Json("""{"access_token":"${h.jwt("u-next", "next")}","refresh_token":"r-next","user":{"id":"u-next"}}""")
        h.app.session.signIn("next@example.invalid", "pw")
        runCurrent()
        assertEquals("u-next", h.app.session.userID)
        assertNull(h.app.now.lastSeen)
        assertFalse(h.app.now.workLook(h.now())?.knowsNumbers == true && h.app.now.workLook(h.now())?.isLive == false, "다음 사람 화면에 앞 사람 숫자가 있다")
    }

    /** 로그아웃을 거치지 않고 다른 계정으로 바로 바뀌어도(세대만 오른다) 앞 사람 값이 서지 않는다. */
    @Test
    fun switchingAccountsWithoutSigningOutHidesTheValue() = runTest {
        val h = harness(saved())
        h.signIn()
        assertNotNull(h.app.now.lastSeen)
        h.tokenReply = Reply.Json("""{"access_token":"${h.jwt("u-next", "next")}","refresh_token":"r-next","user":{"id":"u-next"}}""")
        h.app.session.signIn("next@example.invalid", "pw")
        assertEquals("u-next", h.app.session.userID)
        assertNull(h.app.now.lastSeen, "계정이 바뀌었는데 앞 사람 값을 읽는다")
    }

    // ---------------------------------------------------------------- ② 근무가 두 번 시작되는지

    @Test
    fun startBeforeTheAnswerSendsNothingAndAfterItSendsOne() = runTest {
        val gate = CompletableDeferred<Unit>()
        val server = PhoneGroupWorkServer().apply { hasGroup = true; opensOnStart = true }
        val held = Held { r -> if (r.rpcName == "my_work_state" && !gate.isCompleted) Reply.Gate(gate, server.route(r)!!) else null }
        val h = harness(saved(), server, held)
        h.signIn()
        h.app.now.refresh()
        runCurrent()
        repeat(3) { h.app.work.clockIn() }
        runCurrent()
        assertEquals(0, h.count("work_phone_start"), "서버가 내 근무를 답하기 전에 근무를 시작했다")
        assertNull(h.app.now.pendingWork, "아무것도 안 보냈는데 화면이 근무 중으로 바뀐다")
        assertFalse(h.app.now.isWorkBusy)
        assertNull(h.app.now.workNotice, "누를 수 없는 단추가 안내를 세웠다")
        assertFalse(h.app.work.showsWorkControl)
        assertNotNull(h.app.now.workLook(h.now()), "단추 자리는 있어야 한다")
        gate.complete(Unit)
        advanceUntilIdle()
        assertTrue(h.app.work.showsWorkControl, "답이 왔는데 단추가 안 켜졌다")
        h.app.work.clockIn()
        advanceUntilIdle()
        assertEquals(1, h.count("work_phone_start"))
        h.assertClean()
    }

    /** 저장한 값은 '근무 안 함'인데 맥에서 이미 시작했다 — 답이 오면 '근무 중'으로 바뀌고 시작 요청은 없다. */
    @Test
    fun workStartedOnTheMacMeanwhileIsNotStartedAgain() = runTest {
        val h = harness(saved(), PhoneGroupWorkServer().apply { hasGroup = true; working = true })
        assertFalse(assertNotNull(h.app.now.workLook(h.now())).card.isWorking)
        h.signIn()
        h.app.work.clockIn()
        h.app.now.refresh()
        advanceUntilIdle()
        assertTrue(h.app.now.isMyWorkOpen)
        assertTrue(assertNotNull(h.app.now.workLook(h.now())).isLive)
        assertEquals(0, h.count("work_phone_start"), "이미 근무 중인데 시작 요청이 나갔다")
    }

    @Test
    fun stopBeforeTheAnswerSendsNothing() = runTest {
        val h = harness(saved(working = true))
        assertTrue(assertNotNull(h.app.now.workLook(h.now())).card.isWorking, "전제: 마지막 값은 근무 중")
        h.signIn()
        h.app.work.clockOut()
        advanceUntilIdle()
        assertEquals(0, h.count("work_phone_stop"))
        assertNull(h.app.now.pendingWork)
    }

    @Test
    fun failureKeepsTheLastValuesAndTheButtonStaysOff() = runTest {
        val server = PhoneGroupWorkServer().apply { hasGroup = true }
        val h = harness(saved(), server, Held { r -> if (r.rpcName == "my_work_state") Reply.Json("{}", 503) else null })
        h.signIn()
        h.app.now.refresh()
        advanceUntilIdle()
        val look = assertNotNull(h.app.now.workLook(h.now()))
        assertFalse(look.isLive)
        assertEquals(1234, look.card.todaySeconds)
        assertEquals(25_200, look.card.weekSeconds)
        assertNotNull(h.app.now.notice)
        assertFalse(h.app.work.showsWorkControl)
        h.app.work.clockIn()
        assertEquals(0, h.count("work_phone_start"))
    }

    // ---------------------------------------------------------------- ③ 어제 값을 오늘 것처럼 보이지 않는다

    @Test
    fun sameDayShowsFrozenValues() {
        val seed = saved(at = at("2026-09-17T04:53:00Z"), working = true)
        val now = at("2026-09-17T05:05:00Z")
        val look = NowWorkLook.saved(seed, now)
        assertTrue(look.knowsState && look.knowsNumbers && !look.isLive && look.card.isWorking)
        assertEquals(1234, look.card.todaySeconds)
        assertEquals(1234, NowWorkLook.saved(seed, now.addingTimeInterval(30.0)).card.todaySeconds, "답이 오기 전인데 초를 센다")
        assertEquals("5명 근무 중 · 12분 전", NowLastSeenRules.workingLine(seed.group, now))
    }

    /** 자정(KST) 앞뒤: 오늘 0 · 상태와 근무 중 줄은 자리만 · 이번 주는 그 값. */
    @Test
    fun midnightEdge() {
        val seed = saved(at = at("2026-09-16T14:59:00Z"), working = true)
        val before = NowWorkLook.saved(seed, at("2026-09-16T14:59:59Z"))
        assertTrue(before.knowsState)
        assertEquals(1234, before.card.todaySeconds)
        val midnight = at("2026-09-16T15:00:00Z")
        val after = NowWorkLook.saved(seed, midnight)
        assertFalse(after.knowsState, "어제 상태가 오늘 것으로 보인다")
        assertFalse(after.card.isWorking, "날이 바뀌었는데 단추가 [근무 종료]다")
        assertEquals(0, after.card.todaySeconds)
        assertEquals(25_200, after.card.weekSeconds)
        assertNull(NowLastSeenRules.workingLine(seed.group, midnight))
    }

    @Test
    fun mondayEdge() {
        val seed = saved(at = at("2026-09-20T14:50:00Z"))
        assertEquals(25_200, NowWorkLook.saved(seed, at("2026-09-20T14:59:59Z")).card.weekSeconds)
        val monday = NowWorkLook.saved(seed, at("2026-09-20T15:00:00Z"))
        assertEquals(0, monday.card.todaySeconds)
        assertEquals(0, monday.card.weekSeconds, "지난주 값이 이번 주로 보인다")
        assertTrue(monday.card.goalHours == 40 && monday.canEditGoal, "목표 줄의 자리가 달라졌다")
    }

    @Test
    fun nothingSavedIsOnlyPlaces() = runTest {
        val h = harness(null)
        val look = assertNotNull(h.app.now.workLook(h.now()))
        assertFalse(look.knowsNumbers || look.knowsState || look.isLive)
        assertTrue(assertIs<NowSavedArea.Group>(h.app.now.savedArea(h.now())).look.isPlaceholder)
        assertFalse(h.app.now.showsLaunchLook, "저장한 값이 없는데 첫 화면을 바꿨다")
    }

    /** 이 파일을 모르는 조립(Windows · 앞 시험들)은 판 21 과 같다 — 자리만 잡는 카드도 없다. */
    @Test
    fun withoutAStorageNothingChanges() = runTest {
        val h = PhoneHarness(this)
        assertNull(h.app.now.workLook(h.now()))
        assertNull(h.app.now.savedArea(h.now()))
        assertFalse(h.app.now.showsLaunchLook)
    }

    @Test
    fun workingLineText() {
        val start = at("2026-09-17T00:00:00Z")
        val group = assertNotNull(saved(at = start).group)
        assertEquals("5명 근무 중 · 방금", NowLastSeenRules.workingLine(group, start.addingTimeInterval(20.0)))
        assertEquals("5명 근무 중 · 3시간 전", NowLastSeenRules.workingLine(group, start.addingTimeInterval(3 * 3600.0 + 60)))
        assertNull(NowLastSeenRules.workingLine(group.copy(workingCount = 0), start), "서버가 답하기 전에 '근무 중인 사람이 없어요'가 보인다")
        assertNull(NowLastSeenRules.workingLine(group.copy(workingCount = null), start))
    }

    @Test
    fun brokenOrOldFileIsNothing() {
        val text = NowLastSeenCodec.encode(saved())
        assertNotNull(NowLastSeenCodec.decode(text, PhoneHarness.ME))
        assertNull(NowLastSeenCodec.decode(text, "u-other"))
        assertNull(NowLastSeenCodec.decode(text, null))
        assertNull(NowLastSeenCodec.decode(text.dropLast(5), PhoneHarness.ME))
        assertNull(NowLastSeenCodec.decode(text.replace("\"version\":1", "\"version\":99"), PhoneHarness.ME))
        assertNull(NowLastSeenCodec.decode(null, PhoneHarness.ME))
    }

    // ---------------------------------------------------------------- ④ 화면만 읽는다 · 쓰는 때 · 물음의 수

    @Test
    fun savedValuesNeverEnterTheServerFields() = runTest {
        val h = harness(saved(working = true))
        h.signIn()
        val now = h.app.now
        assertTrue(now.membership == null && now.teamMembers.isEmpty() && now.teamFetchedAt == null && now.myWork == null)
        assertNull(now.myCard(h.now()), "저장한 값이 서버의 답으로 읽힌다")
        assertFalse(now.isMyWorkOpen)
        assertTrue(now.workingPeople(h.now()).isEmpty())
    }

    @Test
    fun aCompleteRefreshWritesTheNextFirstScreen() = runTest {
        val h = harness(null)
        h.signIn()
        h.app.now.refresh()
        advanceUntilIdle()
        val text = assertNotNull(h.lastSeen!!.text)
        val file = assertNotNull(NowLastSeenCodec.decode(text, PhoneHarness.ME))
        assertEquals(NowLastSeen.GROUP, file.layout)
        assertEquals("team-1", file.group?.id)
        assertEquals(3600, file.work.weekSeconds)
        assertFalse(file.work.working)
        assertFalse(text.contains("@") || text.contains("email"), "파일에 이메일이 들어 있다")
    }

    @Test
    fun startingWorkWritesAtOnce() = runTest {
        val gate = CompletableDeferred<Unit>()
        var holding = false
        val server = PhoneGroupWorkServer().apply { hasGroup = true; opensOnStart = true }
        val h = harness(null, server, Held { r -> if (holding && r.rpcName == "my_work_state") Reply.Gate(gate, server.route(r)!!) else null })
        h.signIn()
        h.app.now.refresh()
        advanceUntilIdle()
        holding = true
        h.storeScope.launch { h.app.work.clockIn() }
        runCurrent()
        assertEquals(1, h.count("work_phone_start"))
        val file = assertNotNull(NowLastSeenCodec.decode(h.lastSeen!!.text, PhoneHarness.ME))
        assertTrue(file.work.working, "근무를 시작했는데 저장한 값은 '근무 안 함'이다")
        gate.complete(Unit)
        advanceUntilIdle()
    }

    /** 물음의 수는 저장한 값이 있어도 없어도 같다 · 저장한 그룹이 바뀌었으면 그 현황은 버리고 다시 묻는다. */
    @Test
    fun requestCountsStayTheSame() = runTest {
        val names = listOf("team_status_board", "app_user_directory", "team_mine", "my_work_state")
        fun counts(seed: NowLastSeen?): Pair<List<Int>, String?> {
            val h = harness(seed)
            h.signIn()
            h.app.now.refresh()
            advanceUntilIdle()
            h.assertClean()
            return names.map(h::count) to h.app.now.membership?.teamID
        }
        val without = counts(null)
        val with = counts(saved())
        assertEquals(without, with)
        assertEquals(1, with.first[0])
        assertEquals(1, with.first[3])
        val moved = counts(saved(groupID = "team-left"))
        assertEquals(listOf(2, 1, with.first[2], 1), moved.first, "나온 그룹의 현황을 내 현황으로 썼다")
        assertEquals("team-1", moved.second)
    }

    /** 한꺼번에 묻는다: 사람 목록이 늦어도 내 근무 단추는 켜진다. */
    @Test
    fun slowDirectoryDoesNotHoldTheWorkButton() = runTest {
        val gate = CompletableDeferred<Unit>()
        val h = harness(null, held = Held { r -> if (r.rpcName == "app_user_directory") Reply.Gate(gate, Reply.Json("[]")) else null })
        h.signIn()
        h.app.now.refresh()
        runCurrent()
        assertTrue(h.app.work.showsWorkControl, "사람 목록을 기다리느라 근무 단추가 꺼져 있다")
        assertTrue(assertNotNull(h.app.now.workLook(h.now())).isLive)
        gate.complete(Unit)
        advanceUntilIdle()
    }

    /** 내 목표 머리글은 첫 새로고침이 끝날 때까지 저장한 대로 — 칸이 줄었다 늘지 않는다. */
    @Test
    fun theGoalLineHoldsUntilTheFirstRefreshEnds() = runTest {
        val gate = CompletableDeferred<Unit>()
        val h = harness(saved(goalCaption = "내 목표 · 주 40시간"), held = Held { r -> if (r.rpcName == "app_user_directory") Reply.Gate(gate, Reply.Json("[]")) else null })
        h.signIn()
        h.app.now.refresh()
        runCurrent()
        val look = assertNotNull(h.app.now.workLook(h.now()))
        assertTrue(look.isLive)
        assertEquals(3600, look.card.weekSeconds, "서버가 답했는데 저장한 숫자다")
        assertEquals("내 목표 · 주 40시간", look.goalCaption)
        gate.complete(Unit)
        advanceUntilIdle()
        val settled = assertNotNull(h.app.now.workLook(h.now()))
        assertEquals(h.app.now.goalCaption(h.app.now.myCard(h.now())), settled.goalCaption)
    }

    /** 켜는 동안에만 첫 화면을 바꾼다 — 로그인이 끝나면 보통 화면이다. */
    @Test
    fun launchLookOnlyWhileLaunching() = runTest {
        val h = harness(saved())
        assertEquals(SessionPhase.Launching, h.app.session.phase)
        assertTrue(h.app.now.showsLaunchLook)
        assertTrue(assertIs<NowSavedArea.Group>(h.app.now.savedArea(h.now())).look.name == "지난번 그룹")
        h.signIn()
        assertFalse(h.app.now.showsLaunchLook)
        // 금고가 비어 로그인 화면으로 끝나는 실행도 마찬가지다.
        val out = harness(saved())
        assertNull(out.vault.read(SessionVaultKeys.accessToken))
        out.app.start()
        advanceUntilIdle()
        assertEquals(SessionPhase.SignedOut, out.app.session.phase)
        assertFalse(out.app.now.showsLaunchLook)
    }

    @Test
    fun soloLayoutKeepsTheSoloCard() = runTest {
        val h = harness(saved(layout = NowLastSeen.SOLO).copy(solo = NowLastSeen.Solo("내 가입 요청이 있어요")), PhoneGroupWorkServer())
        assertEquals("내 가입 요청이 있어요", assertIs<NowSavedArea.Solo>(h.app.now.savedArea(h.now())).solo.pendingLine)
        h.signIn()
        h.app.now.refresh()
        advanceUntilIdle()
        assertEquals(0, h.count("team_status_board"))
        assertEquals(1, h.count("my_work_state"))
        assertEquals(NowLastSeen.SOLO, NowLastSeenCodec.decode(h.lastSeen!!.text, PhoneHarness.ME)?.layout)
    }

    // ---------------------------------------------------------------- ⑤ 〔판 23〕 서버가 받은 근무만 남긴다

    private fun savedWorking(file: MemoryLastSeen) = assertNotNull(NowLastSeenCodec.decode(file.text, PhoneHarness.ME), "저장한 값").work.working

    /** 앱이 꺼졌다 켜졌다: 같은 파일로 새 앱을 만든다(서버가 답하기 전의 첫 화면). */
    private fun TestScope.reopened(file: MemoryLastSeen): PhoneHarness = harness(NowLastSeenCodec.decode(file.text, PhoneHarness.ME))

    private fun PhoneHarness.firstScreenWorking() = assertNotNull(app.now.workLook(now()), "첫 화면의 내 카드").card.isWorking

    /**
     * [근무 시작] · [근무 종료]의 답을 기다리는 채 앱이 뒤로 가고 그대로 꺼졌다(답은 실패다). 다음에 켜면 누르기 전 상태다.
     * 기준선: 저장하는 순간 화면의 카드는 누른 대로다.
     */
    @Test
    fun anUnansweredPressIsNotSaved() = runTest {
        for (starting in listOf(true, false)) {
            val server = PhoneGroupWorkServer().apply { hasGroup = true; working = !starting }
            val gate = CompletableDeferred<Unit>()
            if (starting) server.start = Reply.Gate(gate, Reply.Offline) else server.stop = Reply.Gate(gate, Reply.Offline)
            val h = harness(null, server)
            h.signIn()
            h.app.now.refresh()
            advanceUntilIdle()
            val job = h.storeScope.launch { if (starting) h.app.work.clockIn() else h.app.work.clockOut() }
            runCurrent()
            assertEquals(starting, h.firstScreenWorking(), "준비: 화면은 누른 대로")
            h.app.now.appDidEnterBackground()
            val file = MemoryLastSeen(h.lastSeen!!.text) // 여기서 앱이 꺼졌다
            assertEquals(!starting, savedWorking(file), "시작=$starting — 서버가 안 받은 근무를 남겼다")
            assertEquals(!starting, reopened(file).firstScreenWorking(), "시작=$starting — 다시 켠 첫 화면이 틀렸다")
            gate.complete(Unit)
            advanceUntilIdle()
            job.join()
            h.app.now.appDidEnterBackground()
            assertEquals(!starting, savedWorking(h.lastSeen), "시작=$starting — 실패한 뒤에도 누르기 전 그대로여야 한다")
        }
    }

    /** 인터넷이 끊긴 채 정상으로 근무하던 사람: 새로고침이 실패해도, 앱을 나가도, 다시 켜서 또 실패해도 '근무 중' 그대로다. */
    @Test
    fun aWorkingPersonWhoLosesTheNetworkStaysWorkingAfterReopening() = runTest {
        var offline = false
        val held = Held { if (offline) Reply.Offline else null }
        val h = harness(null, PhoneGroupWorkServer().apply { hasGroup = true; working = true }, held)
        h.signIn()
        h.app.now.refresh()
        advanceUntilIdle()
        assertTrue(savedWorking(h.lastSeen!!), "준비")
        offline = true
        h.app.now.refresh()
        advanceUntilIdle()
        h.app.now.appDidEnterBackground()
        assertTrue(savedWorking(h.lastSeen), "인터넷이 끊긴 채 나갔더니 '근무 안 함'이 남았다")
        // 인터넷 없이 [근무 종료]를 눌러 실패한 뒤 나가도 근무 중이다.
        h.app.work.clockOut()
        advanceUntilIdle()
        h.app.now.appDidEnterBackground()
        assertTrue(savedWorking(h.lastSeen), "실패한 종료가 '근무 안 함'으로 남았다")
        val again = harness(NowLastSeenCodec.decode(h.lastSeen.text, PhoneHarness.ME), held = held)
        assertTrue(again.firstScreenWorking(), "다시 켠 첫 화면")
        again.signIn()
        again.app.now.refresh()
        advanceUntilIdle()
        assertTrue(again.firstScreenWorking(), "인터넷이 없어 못 물었는데 '근무 안 함'으로 바뀌었다")
        again.app.now.appDidEnterBackground()
        assertTrue(savedWorking(again.lastSeen!!), "못 물은 채 나갔더니 남은 값이 바뀌었다")
    }

    /** 서버가 시작을 받은 바로 뒤 인터넷이 끊겨 새로고침을 못 했다 — 받은 근무라 남긴다. */
    @Test
    fun anAcceptedStartIsKeptWithoutARefresh() = runTest {
        var offline = false
        val server = PhoneGroupWorkServer().apply { hasGroup = true }
        val h = harness(null, server, Held { r -> if (offline && r.rpcName != "work_phone_start") Reply.Offline else null })
        h.signIn()
        h.app.now.refresh()
        advanceUntilIdle()
        offline = true
        h.app.work.clockIn()
        advanceUntilIdle()
        h.app.now.appDidEnterBackground()
        assertTrue(savedWorking(h.lastSeen!!), "서버가 받은 근무를 안 남겼다")
        assertTrue(reopened(h.lastSeen).firstScreenWorking())
    }

    /**
     * 서버가 [근무 시작]을 받은 뒤 인터넷이 끊겨 새로고침을 한 번도 못 했다. 그대로 [근무 종료]를 눌러 실패하면 근무는 서버에 열려 있다 —
     * 화면 · 저장 · 위젯 모두 '근무 중'이어야 한다(답을 기다리는 동안 나가도). 거꾸로 받은 종료 뒤의 실패한 시작은 '근무 안 함'이다.
     */
    @Test
    fun aFailedPressAfterAnAcceptedOneReturnsToTheAcceptedOne() = runTest {
        for (starting in listOf(true, false)) {
            var offline = false
            val gate = CompletableDeferred<Unit>()
            val accepted = if (starting) "work_phone_start" else "work_phone_stop"
            val refused = if (starting) "work_phone_stop" else "work_phone_start"
            val server = PhoneGroupWorkServer().apply { hasGroup = true; working = !starting }
            val h = harness(null, server, Held { r ->
                when {
                    !offline || r.rpcName == accepted -> null
                    r.rpcName == refused -> Reply.Gate(gate, Reply.Offline)
                    else -> Reply.Offline
                }
            })
            h.signIn()
            h.app.now.refresh()
            advanceUntilIdle()
            offline = true
            if (starting) h.app.work.clockIn() else h.app.work.clockOut()
            advanceUntilIdle()
            assertEquals(starting, h.app.now.isMyWorkOpen, "준비: 서버가 앞의 누름을 받았다")
            h.clockShift += 60.0
            val today = assertNotNull(h.app.now.myCard(h.now())).todaySeconds
            val job = h.storeScope.launch { if (starting) h.app.work.clockOut() else h.app.work.clockIn() }
            runCurrent()
            assertEquals(!starting, h.app.now.isMyWorkOpen, "준비: 화면은 새로 누른 대로")
            assertEquals(today, assertNotNull(h.app.now.myCard(h.now())).todaySeconds, "앞의 누름부터 센 오늘 누적이 사라졌다")
            h.app.now.appDidEnterBackground()
            assertEquals(starting, savedWorking(h.lastSeen!!), "받은 시작=$starting — 답을 기다리는 사이 나갔더니 옛 값이 남았다")
            gate.complete(Unit)
            advanceUntilIdle()
            job.join()
            assertEquals(starting, h.app.now.isMyWorkOpen, "받은 시작=$starting — 실패가 앞의 누름까지 되돌렸다")
            h.app.now.appDidEnterBackground()
            assertEquals(starting, savedWorking(h.lastSeen))
            assertEquals(starting, assertNotNull(h.app.now.widgetCard(h.now())).isWorking, "위젯에 실릴 값")
        }
    }
}
