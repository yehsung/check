// 원본: 없음 — 〔판 14 · A48〕 내 주간 목표 와이어 · 판정 시험(계약 A48-personal-weekly-goal-contract.md 2절 · 7절). 아이폰 · 맥은 같은 표로 짠다.
package com.yehsung.aingcheck.core.wire.models

import com.yehsung.aingcheck.core.wire.json.SwiftJson
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertNull
import kotlin.test.assertTrue

class WeeklyGoalWireTest {
    private fun goal(json: String) = WeeklyGoalWire.goal(SwiftJson.decode(MyWeeklyGoalResponse.serializer(), json))
    private fun ok(json: String): MyWeeklyGoal = assertIs<MyWeeklyGoalOutcome.Ok>(goal(json)).goal
    private fun set(json: String) = WeeklyGoalWire.set(SwiftJson.decode(WeeklyGoalSetResponse.serializer(), json))

    private val group20 = """{"source":"group","goal_hours":20,"team_id":" g-1 ","team_name":"주말 스터디","name_hidden":false}"""
    private val personal30 = """{"source":"personal","goal_hours":30,"team_id":null,"team_name":null,"name_hidden":false}"""
    private val none = """{"source":"none","goal_hours":null,"team_id":null,"team_name":null,"name_hidden":false}"""
    private fun body(enabled: Boolean, goalHours: String, effective: String, whenOn: String, groups: String = "[{},{}]") =
        """{"status":"ok","enabled":$enabled,"goal_hours":$goalHours,"goal_updated_at":"2026-12-08T08:40:00.123+00:00","effective":$effective,""" +
            """"effective_when_on":$whenOn,"groups":$groups,"week_start":"2026-12-07","week_seconds":36000,"today_seconds":7200,"is_working":true,""" +
            """"working_since":"2026-12-08T07:00:00+00:00","stale":false,"server_now":"2026-12-08T09:00:00+00:00"}"""

    @Test
    fun decodesOkWithBothPicks() {
        val g = ok(body(false, "30", group20, personal30))
        assertFalse(g.enabled)
        assertEquals(30, g.goalHours)
        assertEquals(WeeklyGoalPick(WeeklyGoalSource.Group, 20, "g-1", "주말 스터디", false), g.effective, "팀 id 는 앞뒤 공백을 걷는다")
        assertEquals(WeeklyGoalPick(WeeklyGoalSource.Personal, 30, null, null, false), g.effectiveWhenOn)
        assertEquals(2, g.groupCount)
    }

    @Test
    fun unknownOrOutOfRangeReadsAsNoGoal() {
        assertEquals(WeeklyGoalPick.none, WeeklyGoalWire.pick(SwiftJson.decode(WeeklyGoalPickRow.serializer(), """{"source":"team","goal_hours":20}""")), "모르는 출처")
        assertEquals(WeeklyGoalPick.none, WeeklyGoalWire.pick(SwiftJson.decode(WeeklyGoalPickRow.serializer(), """{"source":"group","goal_hours":0}""")), "0시간")
        assertEquals(WeeklyGoalPick.none, WeeklyGoalWire.pick(SwiftJson.decode(WeeklyGoalPickRow.serializer(), """{"source":"personal","goal_hours":169}""")), "168 넘음")
        assertEquals(WeeklyGoalPick.none, WeeklyGoalWire.pick(SwiftJson.decode(WeeklyGoalPickRow.serializer(), """{"source":"group"}""")), "시간 없음")
        assertEquals(WeeklyGoalPick.none, WeeklyGoalWire.pick(null), "칸 없음")
        assertEquals(WeeklyGoalPick.none, ok(body(true, "null", none, none)).effective)
        assertNull(ok(body(true, "0", none, none)).goalHours, "내 목표 0 은 없음으로")
        assertNull(ok(body(true, "200", none, none)).goalHours)
        assertEquals(168, ok(body(true, "168", none, none)).goalHours, "끝값 168 은 그대로")
        assertEquals(1, ok(body(true, "1", none, none)).goalHours, "끝값 1 은 그대로")
        val blankTeam = WeeklyGoalWire.pick(SwiftJson.decode(WeeklyGoalPickRow.serializer(), """{"source":"group","goal_hours":20,"team_id":"  "}"""))
        assertNull(blankTeam.teamID, "빈 팀 id 는 null")
    }

    @Test
    fun statusesFold() {
        assertEquals(MyWeeklyGoalOutcome.Unauthorized, goal("""{"status":"unauthorized"}"""))
        assertEquals(MyWeeklyGoalOutcome.Unknown("later"), goal("""{"status":"later"}"""))
        assertEquals(WeeklyGoalSetOutcome.Ok(30), set("""{"status":"ok","goal_hours":30,"updated_at":"2026-12-08T08:40:00+00:00"}"""))
        assertEquals(WeeklyGoalSetOutcome.Ok(null), set("""{"status":"ok","goal_hours":null,"updated_at":"2026-12-08T08:40:00+00:00"}"""))
        assertEquals(WeeklyGoalSetOutcome.Invalid, set("""{"status":"invalid"}"""))
        assertEquals(WeeklyGoalSetOutcome.Unauthorized, set("""{"status":"unauthorized"}"""))
        assertEquals(WeeklyGoalSetOutcome.Unknown(null), set("""{}"""))
    }

    /** `p_hours` 는 늘 싣는다 — 비우기는 JSON null(키를 빼면 PostgREST 가 함수를 못 찾는다). 고른 그룹이 없으면 `{}`. */
    @Test
    fun requestBodies() {
        assertEquals("""{"p_hours":30}""", SwiftJson.encode(WeeklyGoalSetRequest.serializer(), WeeklyGoalSetRequest(30)))
        assertEquals("""{"p_hours":null}""", SwiftJson.encode(WeeklyGoalSetRequest.serializer(), WeeklyGoalSetRequest(null)))
        assertEquals("""{}""", SwiftJson.encode(MyWeeklyGoalRequest.serializer(), MyWeeklyGoalRequest(null)))
        assertEquals("""{"p_team_id":"g-1"}""", SwiftJson.encode(MyWeeklyGoalRequest.serializer(), MyWeeklyGoalRequest("g-1")))
        assertEquals("/rest/v1/rpc/my_weekly_goal", WeeklyGoalWire.goalPath)
        assertEquals("/rest/v1/rpc/my_weekly_goal_set", WeeklyGoalWire.setPath)
    }

    /** 고리 목표 표(android-v14-a48-done.md 2절 — 세 기기 같은 표). */
    @Test
    fun ringGoalTable() {
        val off = ok(body(false, "30", group20, personal30))
        val onPersonal = ok(body(true, "30", personal30, personal30))
        val onGroup = ok(body(true, "null", group20, group20))
        val onNone = ok(body(true, "null", none, none))
        val today = RingGoal(20, WeeklyGoalSource.Group)
        assertEquals(today, WeeklyGoalRules.ringGoal(null, false, 20), "못 받음 = 지금 규칙")
        assertEquals(RingGoal(null, WeeklyGoalSource.None), WeeklyGoalRules.ringGoal(null, false, null), "못 받음 · 그룹 없음 = 고리 없음")
        assertEquals(today, WeeklyGoalRules.ringGoal(off, false, 20), "출시 빌드 · 꺼짐 = 지금 규칙(내 목표 30 이 있어도)")
        assertEquals(RingGoal(null, WeeklyGoalSource.None), WeeklyGoalRules.ringGoal(off, false, null), "출시 빌드 · 꺼짐 · 그룹 없음 = 지금처럼 고리 없음")
        assertEquals(RingGoal(30, WeeklyGoalSource.Personal), WeeklyGoalRules.ringGoal(off, true, 20), "디버그 미리 보기 = 켠 뒤 고르기")
        assertEquals(RingGoal(30, WeeklyGoalSource.Personal), WeeklyGoalRules.ringGoal(onPersonal, false, 20), "켜짐 · 내 목표")
        assertEquals(RingGoal(30, WeeklyGoalSource.Personal), WeeklyGoalRules.ringGoal(onPersonal, false, null), "켜짐 · 그룹 없이 내 목표")
        assertEquals(RingGoal(45, WeeklyGoalSource.Group), WeeklyGoalRules.ringGoal(onGroup, false, 45), "켜짐 · 그룹 = 소속 값(연필로 막 고친 값)")
        assertEquals(RingGoal(20, WeeklyGoalSource.Group), WeeklyGoalRules.ringGoal(onGroup, false, null), "켜짐 · 그룹 · 소속 모름 = 응답 값")
        assertEquals(RingGoal(null, WeeklyGoalSource.None), WeeklyGoalRules.ringGoal(onNone, false, 20), "켜짐 · 없음 = 고리 없음(60 으로 채우지 않는다)")
    }

    @Test
    fun settingsRowAndSuggestion() {
        val off = ok(body(false, "30", group20, personal30))
        val on = ok(body(true, "null", group20, group20))
        assertFalse(WeeklyGoalRules.showsSettingsRow(null, true), "받기 전엔 없다")
        assertFalse(WeeklyGoalRules.showsSettingsRow(off, false), "출시 빌드 · 꺼짐")
        assertTrue(WeeklyGoalRules.showsSettingsRow(off, true), "디버그 미리 보기")
        assertTrue(WeeklyGoalRules.showsSettingsRow(on, false), "켜짐")
        assertEquals("주 30시간", WeeklyGoalRules.rowValue(off))
        assertEquals("없음", WeeklyGoalRules.rowValue(on))
        assertEquals(30, WeeklyGoalRules.suggestedHours(off), "내 목표")
        assertEquals(20, WeeklyGoalRules.suggestedHours(on), "없으면 고리의 그룹 목표")
        assertEquals(40, WeeklyGoalRules.suggestedHours(ok(body(true, "null", none, none))), "그것도 없으면 40")
        assertEquals(40, WeeklyGoalRules.suggestedHours(null))
        assertEquals("내 목표 · 주 30시간", WeeklyGoalText.personalCaption(30))
    }
}
