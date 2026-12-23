// 원본: 없음 — 〔판 14 · A48 · 운영 #d_cT61l3wPIo3I(스위치 꺼짐)〕 지금 탭 고리 · 설정 한 벌(WeeklyGoalStore) 시험. 계약 A48-personal-weekly-goal-contract.md 7절.
// 핵심: 출시 빌드 · 스위치 꺼짐이면 지금 탭은 **지금과 한 글자도 다르지 않다**(내 목표를 정해 둔 계정이어도). 읽는 때는 처음 · 앞으로 올 때 · 그룹을 바꿀 때 · 저장 뒤뿐.
package com.yehsung.aingcheck.core.stores.now

import com.yehsung.aingcheck.core.session.ServerGateRecheckReason
import com.yehsung.aingcheck.core.stores.messages.Reply
import com.yehsung.aingcheck.core.stores.messages.StoreHarness
import com.yehsung.aingcheck.core.wire.models.WeeklyGoalSource
import com.yehsung.aingcheck.core.wire.models.WeeklyGoalText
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
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class A48WeeklyGoalNowTest {
    /** 내 주간 목표 서버(같은 운영 모양). [goal] = 정해 둔 내 목표(꺼져 있어도 남는다) · [enabled] = 서버 스위치. */
    private class GoalServer {
        var enabled = false
        var goal: Int? = 30
        var missing = false
        var offline = false
        var setReply: Reply? = null
        var gate: CompletableDeferred<Unit>? = null
        var groupGoals = mapOf("g-1" to 20, "g-2" to 40)

        private fun pick(teamID: String?): String {
            val id = teamID ?: groupGoals.keys.firstOrNull() ?: return NONE
            val hours = groupGoals[id] ?: return NONE
            return """{"source":"group","goal_hours":$hours,"team_id":"$id","team_name":"그룹 $id","name_hidden":false}"""
        }
        private fun personal(h: Int) = """{"source":"personal","goal_hours":$h,"team_id":null,"team_name":null,"name_hidden":false}"""

        fun goalReply(r: RecordedRequest): Reply {
            if (missing) return Reply.missingFunction
            if (offline) return Reply.Offline
            val team = Regex("\"p_team_id\":\"([^\"]+)\"").find(r.bodyText)?.groupValues?.get(1)
            val whenOn = goal?.let(::personal) ?: pick(team)
            val effective = if (enabled) whenOn else pick(team)
            val body = """{"status":"ok","enabled":$enabled,"goal_hours":${goal ?: "null"},"goal_updated_at":null,"effective":$effective,""" +
                """"effective_when_on":$whenOn,"groups":[],"week_start":"2026-09-14","week_seconds":0,"today_seconds":0,"is_working":false,""" +
                """"working_since":null,"stale":false,"server_now":"2026-09-17T05:05:00+00:00"}"""
            return gate?.let { Reply.Gate(it, Reply.Json(body)) } ?: Reply.Json(body)
        }

        fun setReply(r: RecordedRequest): Reply {
            setReply?.let { return it }
            val hours = Regex("\"p_hours\":(\\d+)").find(r.bodyText)?.groupValues?.get(1)?.toInt()
            goal = hours
            return Reply.Json("""{"status":"ok","goal_hours":${hours ?: "null"},"updated_at":"2026-09-17T05:05:00+00:00"}""")
        }

        companion object {
            const val NONE = """{"source":"none","goal_hours":null,"team_id":null,"team_name":null,"name_hidden":false}"""
        }
    }

    private class Rig(val h: StoreHarness, val server: GroupNowServer, val goals: GoalServer, val store: NowStore) {
        fun count(rpc: String) = h.storeRequests.count { it.rpcName == rpc }
        fun bodies(rpc: String) = h.storeRequests.filter { it.rpcName == rpc }.map { it.bodyText }
        val weekly: WeeklyGoalStore get() = assertNotNull(store.weeklyGoal)
    }

    private suspend fun TestScope.rig(
        preview: Boolean? = false,
        setup: (GroupNowServer, GoalServer) -> Unit = { _, _ -> },
    ): Rig {
        val server = GroupNowServer()
        val goals = GoalServer()
        setup(server, goals)
        val h = StoreHarness(this) { r ->
            when (r.rpcName) {
                "my_weekly_goal" -> goals.goalReply(r)
                "my_weekly_goal_set" -> goals.setReply(r)
                else -> server.route(r)
            }
        }
        h.serverMode = TestServerMode.group
        h.signIn()
        val store = NowStore(
            h.context, h.storeScope, NowTodoStorage("/mem/aing", InMemoryTodoFileSystem()), runsPeriodicRefresh = false, ManualScheduler(),
            weeklyGoalPreview = preview,
        )
        store.appDidBecomeActive()
        advanceUntilIdle()
        return Rig(h, server, goals, store)
    }

    /**
     * 출시 빌드 · 스위치 꺼짐(운영 지금): 내 목표 30 을 정해 둔 계정이어도 내 카드 · 머리글 · 연필은 내 주간 목표를 모르는 조립(판 13)과 **같다**.
     * 같은 서버로 두 조립을 세워 카드를 통째로 댄다. 설정 줄은 숨는다. 읽기는 고른 그룹을 실어 한 번.
     */
    @Test
    fun releaseBuildWithSwitchOffLooksExactlyLikeToday(): Unit = runTest {
        val today = rig(preview = null)
        assertNull(today.store.weeklyGoal, "모르는 조립")
        assertEquals(0, today.count("my_weekly_goal"), "모르는 조립은 부르지 않는다")
        val release = rig(preview = false)
        assertEquals(listOf("""{"p_team_id":"g-1"}"""), release.bodies("my_weekly_goal"), "고른 그룹을 싣고 한 번")
        assertNotNull(release.weekly.goal, "응답을 받았다(받지 않았으면 이 시험은 아무것도 재지 않는다)")
        assertEquals(30, release.weekly.goal?.goalHours)
        assertFalse(release.weekly.goal!!.enabled)

        val now = release.h.now()
        val card = assertNotNull(release.store.myCard(now))
        assertEquals(today.store.myCard(now), card, "내 카드가 한 칸도 다르지 않다")
        assertEquals(20, card.goalHours)
        assertEquals(today.store.goalCaption(today.store.myCard(now)), release.store.goalCaption(card))
        assertEquals(NowText.groupGoalCaption("주말 스터디", 20), release.store.goalCaption(card))
        assertEquals(today.store.showsGoalEdit, release.store.showsGoalEdit)
        assertTrue(release.store.showsGoalEdit, "그룹장 연필은 그대로")
        assertFalse(release.store.ringIsPersonal)
        assertFalse(release.weekly.showsSettingsRow, "출시 빌드 · 꺼짐 = 설정 줄 없음")
        release.h.assertClean()
    }

    /** 디버그 빌드 미리 보기: 꺼져 있어도 고리는 내 목표 30 · 머리글 "내 목표 · 주 30시간" · 그룹 연필 숨김 · 설정 줄 있음. */
    @Test
    fun debugPreviewDrawsPersonalGoal(): Unit = runTest {
        val rig = rig(preview = true)
        val card = assertNotNull(rig.store.myCard(rig.h.now()))
        assertEquals(30, card.goalHours)
        assertTrue(card.hasGoal)
        assertEquals("내 목표 · 주 30시간", rig.store.goalCaption(card))
        assertTrue(rig.store.ringIsPersonal)
        assertTrue(rig.store.canEditGoal, "그룹장 권한은 그대로")
        assertFalse(rig.store.showsGoalEdit, "고리가 내 목표면 그룹 목표 연필을 숨긴다")
        assertTrue(rig.weekly.showsSettingsRow)
        assertEquals(WeeklyGoalText.hours(30), rig.weekly.rowValue)
    }

    /** 켠 뒤(출시 빌드): 내 목표가 있으면 그것 · 없고 그룹도 없으면 고리 없음(60 으로 채우지 않는다). */
    @Test
    fun switchedOnFollowsEffective(): Unit = runTest {
        val rig = rig { _, g -> g.enabled = true }
        assertEquals(30, rig.store.myCard(rig.h.now())?.goalHours)
        assertTrue(rig.store.ringIsPersonal)
        assertTrue(rig.weekly.showsSettingsRow, "켜지면 출시 빌드도 설정 줄")

        val solo = rig { s, g ->
            g.enabled = true
            g.goal = null
            g.groupGoals = emptyMap()
            s.groups = emptyList()
        }
        val card = assertNotNull(solo.store.myCard(solo.h.now()), "개인도 내 카드")
        assertFalse(card.hasGoal, "목표 없음 = 고리 없음")
        assertNull(solo.store.goalCaption(card))
        assertEquals(WeeklyGoalSource.None, solo.store.ringGoal.source)

        val soloWithGoal = rig { s, g ->
            g.enabled = true
            g.goal = 12
            g.groupGoals = emptyMap()
            s.groups = emptyList()
        }
        val mine = assertNotNull(soloWithGoal.store.myCard(soloWithGoal.h.now()))
        assertEquals(12, mine.goalHours, "그룹 없이 내 목표만 있어도 고리")
        assertEquals("내 목표 · 주 12시간", soloWithGoal.store.goalCaption(mine))
        assertNull(soloWithGoal.store.membership)
    }

    /** 되돌린 서버(함수 없음 404): 설정 줄 숨김 · 고리는 지금 규칙. 다음 앞으로 올 때 다시 묻는다. */
    @Test
    fun missingFunctionKeepsTodayAndHidesRow(): Unit = runTest {
        val rig = rig(preview = true) { _, g -> g.missing = true }
        assertTrue(rig.weekly.isMissing)
        assertFalse(rig.weekly.showsSettingsRow)
        assertEquals(20, rig.store.myCard(rig.h.now())?.goalHours, "고른 그룹 목표 그대로")
        assertFalse(rig.store.ringIsPersonal)
        assertTrue(rig.store.showsGoalEdit)
        rig.goals.missing = false
        rig.store.appDidEnterBackground()
        rig.store.appDidBecomeActive()
        advanceUntilIdle()
        assertFalse(rig.weekly.isMissing, "함수가 돌아오면 풀린다")
        assertEquals(30, rig.store.myCard(rig.h.now())?.goalHours)
    }

    /** 읽는 때: 60초 틱 · 당겨서 새로고침은 안 읽는다 · 앞으로 올 때 한 번 · 그룹을 바꾸면 그 그룹으로 한 번. */
    @Test
    fun readsOnlyOnForegroundAndGroupChange(): Unit = runTest {
        val rig = rig { s, _ ->
            s.groups = listOf(GroupNowServer.group("g-1", "주말 스터디", role = "owner", goal = 20), GroupNowServer.group("g-2", "호두 연구소", goal = 40))
        }
        assertEquals(1, rig.count("my_weekly_goal"))
        rig.store.refresh()
        advanceUntilIdle()
        rig.store.refresh()
        advanceUntilIdle()
        assertEquals(1, rig.count("my_weekly_goal"), "새로고침마다 읽지 않는다")
        rig.store.appDidEnterBackground()
        rig.store.appDidBecomeActive()
        advanceUntilIdle()
        assertEquals(2, rig.count("my_weekly_goal"), "앞으로 올 때 한 번")
        assertTrue(rig.store.selectGroup("g-2"))
        advanceUntilIdle()
        assertEquals("""{"p_team_id":"g-2"}""", rig.bodies("my_weekly_goal").last(), "고른 그룹으로")
        assertEquals(3, rig.count("my_weekly_goal"))
        assertEquals(40, rig.store.myCard(rig.h.now())?.goalHours, "꺼진 동안은 고른 그룹 목표")
        rig.h.assertClean()
    }

    /** 저장: `{"p_hours":25}` → 바로 25 로 그리고 한 번 더 읽는다 · 위젯을 다시 쓴다. 비우기는 `{"p_hours":null}`. 범위 밖은 보내지 않는다. */
    @Test
    fun saveSendsHoursRedrawsAndRereads(): Unit = runTest {
        val rig = rig(preview = true)
        val sink = RecordingWidgetSink()
        rig.store.widgetSink = sink
        assertTrue(rig.weekly.save(25))
        advanceUntilIdle()
        assertEquals(listOf("""{"p_hours":25}"""), rig.bodies("my_weekly_goal_set"))
        assertEquals(2, rig.count("my_weekly_goal"), "저장 뒤 한 번 더")
        assertEquals(25, rig.store.myCard(rig.h.now())?.goalHours)
        assertEquals(WeeklyGoalText.saved, rig.weekly.notice?.text)
        assertTrue(sink.writes.contains(false), "위젯 스냅숏을 고친다(미루지 않고)")

        assertTrue(rig.weekly.save(null))
        advanceUntilIdle()
        assertEquals("""{"p_hours":null}""", rig.bodies("my_weekly_goal_set").last())
        assertNull(rig.weekly.goal?.goalHours)
        assertEquals(20, rig.store.myCard(rig.h.now())?.goalHours, "비우면 그룹 목표로")
        assertEquals(WeeklyGoalText.cleared, rig.weekly.notice?.text)

        assertFalse(rig.weekly.save(0))
        assertFalse(rig.weekly.save(169))
        assertEquals(2, rig.count("my_weekly_goal_set"), "범위 밖은 보내지 않는다")
        assertEquals(WeeklyGoalText.invalid, rig.weekly.notice?.text)

        rig.goals.setReply = Reply.Json("""{"status":"invalid"}""")
        assertFalse(rig.weekly.save(50))
        assertEquals(WeeklyGoalText.invalid, rig.weekly.notice?.text, "서버 invalid 도 같은 글")
        rig.goals.setReply = Reply.Offline
        assertFalse(rig.weekly.save(50))
        assertTrue(rig.weekly.notice?.isError == true)
        assertFalse(rig.weekly.isSaving)
    }

    /** 늦게 온 옛 읽기는 저장한 값을 덮지 않는다(저장 전에 떠난 읽기가 저장 뒤에 도착). */
    @Test
    fun lateReadDoesNotOverwriteSave(): Unit = runTest {
        val rig = rig(preview = true)
        val gate = CompletableDeferred<Unit>()
        rig.goals.gate = gate
        rig.weekly.loadInBackground("g-1")
        runCurrent()
        rig.goals.gate = null
        assertTrue(rig.weekly.save(33))
        assertEquals(33, rig.weekly.goal?.goalHours)
        gate.complete(Unit)
        advanceUntilIdle()
        assertEquals(33, rig.weekly.goal?.goalHours, "옛 읽기(30)가 덮지 않는다")
        assertEquals(33, rig.store.myCard(rig.h.now())?.goalHours)
    }

    /** 읽기 실패(망): 받아 둔 값을 두고(처음이면 지금 규칙) **새로고침마다 다시 묻지 않는다** — 다음 앞으로 올 때 한 번(서버 셈 함수가 하루씩 일곱 번 돈다). */
    @Test
    fun failedReadWaitsForNextForeground(): Unit = runTest {
        val rig = rig(preview = true) { _, g -> g.offline = true }
        assertEquals(1, rig.count("my_weekly_goal"), "읽으려 했다")
        assertNull(rig.weekly.goal)
        assertEquals(20, rig.store.myCard(rig.h.now())?.goalHours, "처음부터 실패면 지금 규칙(고른 그룹 목표)")
        rig.store.refresh()
        advanceUntilIdle()
        rig.store.refresh()
        advanceUntilIdle()
        assertEquals(1, rig.count("my_weekly_goal"), "실패 뒤 새로고침마다 되풀이하지 않는다")
        rig.goals.offline = false
        rig.store.appDidEnterBackground()
        rig.store.appDidBecomeActive()
        advanceUntilIdle()
        assertEquals(2, rig.count("my_weekly_goal"), "다음 앞으로 올 때 한 번")
        assertEquals(30, rig.store.myCard(rig.h.now())?.goalHours, "받으면 미리 보기 고리")
    }

    /** 되돌리는 날(group → legacy): 받아 둔 내 목표를 비운다 — legacy 는 읽지 않으니 설정 줄 · 미리 보기 고리가 옛 값으로 남지 않게. */
    @Test
    fun modeChangeToLegacyClearsGoal(): Unit = runTest {
        val rig = rig(preview = true)
        val groupMine = rig.server.teamMine
        rig.server.teamMine = { if (rig.h.serverMode == TestServerMode.group) groupMine() else Reply.missingFunction }
        assertNotNull(rig.weekly.goal)
        assertTrue(rig.weekly.showsSettingsRow, "전제: 디버그 미리 보기 줄")
        rig.h.serverMode = TestServerMode.legacy
        rig.h.session.recheckServerGate(ServerGateRecheckReason.appConfig)?.join()
        advanceUntilIdle()
        rig.h.session.refreshProfile()
        advanceUntilIdle()
        assertFalse(rig.store.isGroupMode, "전제: legacy 로 돌아갔다")
        assertNull(rig.weekly.goal, "모드가 바뀌면 받아 둔 목표를 비운다")
        assertFalse(rig.weekly.showsSettingsRow)
        assertFalse(rig.store.ringIsPersonal)
        assertEquals(1, rig.count("my_weekly_goal"), "legacy 는 읽지 않는다")
    }

    /** 로그아웃(reset): 받아 둔 값 · 알림을 비운다 — 다음 계정이 앞 계정 목표를 보지 않게. */
    @Test
    fun resetClearsEverything(): Unit = runTest {
        val rig = rig(preview = true)
        assertNotNull(rig.weekly.goal)
        rig.store.reset()
        assertNull(rig.weekly.goal)
        assertNull(rig.weekly.notice)
        assertFalse(rig.weekly.showsSettingsRow)
        assertTrue(rig.weekly.needsLoad("g-1"))
    }
}
