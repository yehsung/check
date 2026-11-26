// 계약: server-contract.md §3-3 · §13-6 I·K·L (g1, 계약서로 먼저 짬 — Swift 골든이 생기면 대조) · checkcore-group-layer.md §3-4 · §8
// 계약: server-contract.md §13-7 (team_status_board.members[].suspended — 11-26 서버 안정화 더함, G04b) — WP-22 시험
//   픽스처: 계약 §3-3 team_status_board 예 · checkcore 초안 ContractDecodeTests.swift(statusBoard · leagueAndPersonRank) · 서버 초안 G02 my_work_state — 전부 합성.
package com.yehsung.aingcheck.core.wire.group

import com.yehsung.aingcheck.core.wire.models.GroupBoard
import com.yehsung.aingcheck.core.wire.models.GroupRole
import com.yehsung.aingcheck.core.wire.models.LeaguePage
import com.yehsung.aingcheck.core.wire.models.MyOpenSession
import com.yehsung.aingcheck.core.wire.models.MyWorkState
import com.yehsung.aingcheck.core.wire.models.PersonCard
import com.yehsung.aingcheck.core.wire.models.PersonRankPage
import com.yehsung.aingcheck.core.wire.models.RPCStatus
import com.yehsung.aingcheck.core.wire.models.RPCStatusWords
import com.yehsung.aingcheck.core.wire.models.TeamWeekRequest
import com.yehsung.aingcheck.core.wire.models.WeekOffsetRequest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

class GroupBoardModelsDecodeTest {
    /** checkcore 초안 `statusBoard` 와 같은 글자(계약 §3-3 예 + 근무 숨김 줄 + 근무 칸 없는 정지 줄). */
    private val board = """
        {"status":"ok","team":{"team_id":"t1","name":"우리","weekly_goal_hours":40,"member_count":12,"my_role":"owner"},
         "week_start":"2026-11-30","now":"2026-12-01T01:02:03Z",
         "members":[{"user_id":"u1","display_name":"가","avatar_url":"https://x/a.jpg","character":"fox","status_message":"…",
           "role":"member","center":null,"focus_mode":false,
           "work":{"visible":true,"is_working":true,"working_since":"2026-12-01T00:00:00Z","today_seconds":12345,"week_seconds":56789,"stale":false}},
          {"user_id":"u2","display_name":"나","role":"deputy","work":{"visible":false,"is_working":null}},
          {"user_id":"u3","display_name":"정지된 사람"}]}
    """.trimIndent()

    // 없으면: 현황 화면이 계약 예를 못 읽거나, 보이기를 끈 사람·정지된 사람의 줄이 빠져 명단(역할·내보내기)이 틀어진다.
    @Test
    fun statusBoardContractExample() {
        val b = decodeWire(GroupBoard.serializer(), board)
        assertEquals("ok", b.status)
        assertEquals("t1", b.team?.teamId)
        assertEquals(GroupRole.owner, GroupRole.resolve(b.team?.myRole))
        assertEquals(40L, b.team?.weeklyGoalHours)
        assertNull(b.team?.weekSecondsTotal, "계약에 없는 제안 칸(Q17)")
        assertEquals("2026-11-30", b.weekStart)
        val members = assertNotNull(b.members)
        assertEquals(listOf("u1", "u2", "u3"), members.map { it.id })
        val first = members[0]
        assertEquals("https://x/a.jpg", first.avatarUrl)
        val firstWork = assertNotNull(first.work)
        assertEquals(56789L, firstWork.weekSeconds)
        assertEquals(12345L, firstWork.todaySeconds)
        assertTrue(firstWork.isVisible)
        assertEquals(false, firstWork.stale)
        assertEquals(PersonCard("u1", "가", "https://x/a.jpg", "fox", "…", false, null, null), first.card)
        val hiddenWork = assertNotNull(members[1].work)
        assertFalse(hiddenWork.isVisible)
        assertNull(hiddenWork.isWorking)
        assertNull(members[2].work, "정지된 그룹원 = 이름만")
        assertEquals(GroupRole.member, GroupRole.resolve(members[2].role))
        assertFalse(members.any { it.suspended }, "suspended 칸이 없는 옛 줄 = false")
    }

    // 〔WP-22〕 없으면: 정지된 그룹원을 가르는 suspended 를 버려 근무 칸을 그리거나, 칸 없는 줄(옛 서버) · 깨진 칸에서 줄이 통째 빠진다(없음 · 깨짐 = false).
    // 정지된 줄도 work 는 객체로 온다(visible false · 값 null) — work == null 로 가르지 않는다.
    @Test
    fun statusBoardSuspendedFlag() {
        val b = decodeWire(
            GroupBoard.serializer(),
            """{"status":"ok","members":[""" +
                """{"user_id":"s1","display_name":"정지","avatar_url":null,"character":"fox","status_message":null,"role":"member","center":null,""" +
                """"focus_mode":null,"badge":null,"suspended":true,"work":{"visible":false,"is_working":null,"working_since":null,"today_seconds":null,"week_seconds":null,"stale":null}},""" +
                """{"user_id":"h1","display_name":"숨김","suspended":false,"work":{"visible":false,"is_working":null}},""" +
                """{"user_id":"o1","display_name":"옛 줄","work":{"visible":true,"is_working":false}},""" +
                """{"user_id":"x1","display_name":"깨진 칸","suspended":"yes","work":{"visible":true,"is_working":true}}]}""",
        )
        val members = assertNotNull(b.members)
        assertEquals(listOf("s1", "h1", "o1", "x1"), members.map { it.id }, "줄은 하나도 빠지지 않는다")
        assertEquals(listOf(true, false, false, false), members.map { it.suspended })
        val suspendedWork = assertNotNull(members[0].work, "정지된 줄도 work 는 객체")
        assertFalse(suspendedWork.isVisible)
        assertEquals("fox", members[0].character, "이름 · 캐릭터는 남는다")
    }

    // 없으면: 줄 하나(user_id 없음)·칸 하나(형 틀림)·모르는 status 때문에 현황 전체가 실패한다.
    @Test
    fun statusBoardIsLossy() {
        val b = decodeWire(
            GroupBoard.serializer(),
            """{"status":"brand_new","team":{"name":"id 없음"},"members":[{"display_name":"id 없음"},{"user_id":"u1","work":{"visible":"yes","week_seconds":"많음","today_seconds":10}}]}""",
        )
        assertNull(RPCStatus.recognized(b.status, RPCStatusWords.teamStatusBoard))
        assertNull(b.team)
        val only = assertNotNull(b.members).single()
        assertEquals("u1", only.userId)
        val work = assertNotNull(only.work)
        assertFalse(work.isVisible, "visible 을 못 읽으면 안 보임으로")
        assertNull(work.weekSeconds)
        assertEquals(10L, work.todaySeconds)
        val off = decodeWire(GroupBoard.serializer(), """{"status":"not_enabled"}""")
        assertEquals(RPCStatus.notEnabled, RPCStatus.recognized(off.status, RPCStatusWords.teamStatusBoard))
        assertNull(off.members)
    }

    // 없으면: 리그 줄의 is_mine · rank · min_visible 이 빠져 '내 그룹' 표시가 틀린다.
    @Test
    fun leagueExample() {
        val league = decodeWire(
            LeaguePage.serializer(),
            """{"status":"ok","week_start":"2026-11-30","min_visible":3,"rows":[{"team_id":"t1","name":"우리","visible_members":4,"avg_seconds":100,
             "total_seconds":400,"working_count":1,"weekly_goal_hours":40,"is_mine":true,"rank":1},{"name":"id 없음"}]}""",
        )
        assertEquals(3L, league.minVisible)
        val row = assertNotNull(league.rows).single()
        assertEquals(true, row.isMine)
        assertEquals(1L, row.rank)
        assertEquals(4L, row.visibleMembers)
        assertEquals(100L, row.avgSeconds)
        assertEquals(400L, row.totalSeconds)
        assertEquals("t1", row.id)
    }

    // 없으면: 사람 줄이 `person` 아래 중첩인 서버(§13-6 I)와 펼친 꼴인 서버(Q16 다른 답) 중 한쪽에서 순위가 빈다.
    @Test
    fun personRankNestedAndFlatAreTheSame() {
        val nested = decodeWire(PersonRankPage.serializer(), """{"status":"ok","week_start":"2026-11-30","rows":[{"person":{"user_id":"u1","display_name":"가"},"week_seconds":10,"rank":1}]}""")
        val flat = decodeWire(PersonRankPage.serializer(), """{"status":"ok","rows":[{"user_id":"u1","display_name":"가","week_seconds":10,"rank":1}]}""")
        assertEquals(nested.rows, flat.rows)
        assertEquals("2026-11-30", nested.weekStart)
        assertEquals(PersonCard("u1", "가"), assertNotNull(nested.rows).single().person)
        assertEquals(10L, assertNotNull(flat.rows).single().weekSeconds)
        val nullPerson = decodeWire(PersonRankPage.serializer(), """{"status":"ok","rows":[{"person":null,"user_id":"u2","week_seconds":5},{"person":null,"week_seconds":1}]}""")
        assertEquals(listOf("u2"), nullPerson.rows?.map { it.id }, "person null 이면 펼친 꼴로 · 그래도 id 가 없으면 줄을 버린다")
        val early = decodeWire(PersonRankPage.serializer(), """{"status":"ok","rows":[]}""")
        assertEquals(emptyList(), early.rows, "들어오기 전 주 = 빈 줄(not_member 아님)")
    }

    // 없으면: 폰 '지금' 탭이 서버 초안 모양(open_session · presence · stale · server_now)을 못 읽는다. 열린 세션 없음(null)도.
    @Test
    fun myWorkStateShapes() {
        val working = decodeWire(
            MyWorkState.serializer(),
            """{"status":"ok","open_session":{"id":"s1","started_at":"2026-12-01T00:00:00.5+00:00","source":"phone"},"today_seconds":3600,
              "week_seconds":7200,"week_start":"2026-11-30","presence":"working","stale":false,"server_now":"2026-12-01T01:00:00+00:00"}""",
        )
        assertEquals(MyOpenSession("s1", "2026-12-01T00:00:00.5+00:00", "phone"), working.openSession)
        assertEquals(MyWorkState.presenceWorking, working.presence)
        assertEquals(3600L, working.todaySeconds)
        assertEquals("2026-11-30", working.weekStart)
        assertEquals(false, working.stale)
        assertEquals("2026-12-01T01:00:00+00:00", working.serverNow)
        val idle = decodeWire(MyWorkState.serializer(), """{"status":"ok","open_session":null,"today_seconds":0,"week_seconds":0,"presence":"off_work"}""")
        assertNull(idle.openSession)
        assertEquals(MyWorkState.presenceOffWork, idle.presence)
        assertNull(decodeWire(MyWorkState.serializer(), """{"status":"ok","open_session":{"started_at":"x"}}""").openSession, "id 없는 세션은 버린다")
        assertEquals("unauthorized", decodeWire(MyWorkState.serializer(), """{"status":"unauthorized"}""").status)
    }

    @Test
    fun weekRequestBodies() {
        assertEquals("""{"p_team_id":"t","p_week_offset":2}""", sortedBody(TeamWeekRequest.serializer(), TeamWeekRequest("t", 2)))
        assertEquals("""{"p_team_id":"t"}""", sortedBody(TeamWeekRequest.serializer(), TeamWeekRequest("t")))
        assertEquals("""{"p_week_offset":0}""", sortedBody(WeekOffsetRequest.serializer(), WeekOffsetRequest(0)))
        assertEquals("{}", sortedBody(WeekOffsetRequest.serializer(), WeekOffsetRequest()))
    }
}
