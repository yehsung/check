package com.yehsung.aingcheck.core.stores.groups

import com.yehsung.aingcheck.core.session.app.SessionClock
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.SwiftISO8601
import com.yehsung.aingcheck.core.wire.models.GroupBoardMember
import com.yehsung.aingcheck.core.wire.models.MemberWork
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** 〔새 디자인 2단계 · 그룹 화면〕 무대 · 그룹 평균 · 이번 주 순위(아이폰 GroupHomeView 와 같은 사실). */
class GroupHomeRulesTest {
    private val now: SwiftDate = SessionClock.demoInstant

    private fun person(
        id: String,
        name: String,
        week: Long,
        working: Boolean = false,
        visible: Boolean = true,
        stale: Boolean = false,
        sinceAgo: Int = 4_800,
        suspended: Boolean = false,
    ) = GroupBoardMember(
        userId = id, displayName = name, role = "member", character = "cat",
        work = MemberWork(
            visible = visible, isWorking = working, workingSince = SwiftISO8601.format(now.addingTimeInterval(-sinceAgo.toDouble())),
            todaySeconds = 0, weekSeconds = week, stale = stale,
        ),
        suspended = suspended,
    )

    private fun home(members: List<GroupBoardMember>, total: Long? = null, me: String = "me") =
        GroupHomeRules.build(members, total, me, goalHours = 40, loadedAt = now, now = now, presenceAt = now)

    @Test
    fun rankingIsWeekSecondsDescendingAndHidesOthersWhoHideWork() {
        val h = home(
            listOf(
                person("a", "하린", 12 * 3600),
                person("b", "다나", 26 * 3600 + 5 * 60, working = true),
                person("c", "숨김", 50 * 3600, visible = false),
                person("me", "지우", 15 * 3600, working = true),
            ),
        )
        assertEquals(listOf("b", "me", "a"), h.ranking.map { it.row.id }, "근무를 숨긴 다른 사람(c)은 순위에 없다 — 시간 많은 순")
        assertEquals(listOf(1, 2, 3), h.ranking.map { it.rank })
        assertEquals("26:05", GroupHomeRules.value(h.ranking[0].row))
    }

    @Test
    fun sameMinuteSharesTheRank() {
        val h = home(listOf(person("a", "가", 3_600), person("b", "나", 3_600 + 30), person("c", "다", 1_800)))
        assertEquals(listOf(1, 1, 3), h.ranking.map { it.rank }, "화면에 같은 1:00 이면 같은 순위, 다음은 3위")
    }

    @Test
    fun myHiddenRowGoesLastWithoutRank() {
        val h = home(listOf(person("me", "지우", 9_000, visible = false), person("a", "하린", 3_600)))
        assertEquals(listOf("a", "me"), h.ranking.map { it.row.id })
        assertNull(h.ranking.last().rank, "근무를 숨긴 나 — 숫자 없는 회색 줄")
        assertEquals("나, 이 그룹엔 근무를 안 보여요", GroupHomeRules.spoken(h.ranking.last(), now))
    }

    @Test
    fun suspendedOthersAreNotRankedNorCountedInAverage() {
        val h = home(listOf(person("a", "하린", 10 * 3600), person("s", "정지", 30 * 3600, suspended = true)), total = 40L * 3600)
        assertEquals(listOf("a"), h.ranking.map { it.row.id })
        assertEquals(40 * 3600, h.averageSeconds, "서버 합 ÷ 보인 사람 수(정지된 사람은 세지 않는다)")
    }

    @Test
    fun stageIsUpToThreeWorkingNotStaleInRankingOrder() {
        val h = home(
            listOf(
                person("a", "가", 5 * 3600, working = true),
                person("b", "나", 9 * 3600, working = true),
                person("c", "다", 7 * 3600, working = true, stale = true),
                person("d", "라", 3 * 3600, working = true),
                person("e", "마", 1 * 3600, working = true),
                person("f", "바", 20 * 3600),
            ),
        )
        assertEquals(listOf("b", "a", "d"), h.stage.map { it.id }, "끊긴 사람(c) · 쉬는 사람(f)은 무대에 서지 않는다 · 최대 셋")
        assertEquals(emptyList(), home(listOf(person("a", "가", 3_600))).stage, "근무 중 0명이면 무대 없음")
    }

    @Test
    fun averageAndGoalPercent() {
        val h = home(listOf(person("a", "가", 10 * 3600), person("b", "나", 20 * 3600)))
        assertEquals(15 * 3600, h.averageSeconds, "서버 합이 없으면 보인 사람 시간의 합 ÷ 수")
        assertEquals(38, GroupHomeRules.goalPercent(h.averageSeconds, 40), "15/40 = 37.5 → 반올림 38")
        assertNull(GroupHomeRules.goalPercent(h.averageSeconds, null))
        assertNull(GroupHomeRules.goalPercent(null, 40))
        assertNull(home(listOf(person("me", "지우", 0, visible = false))).averageSeconds, "보인 사람이 없으면 평균 없음")
    }

    @Test
    fun statusLines() {
        val h = home(
            listOf(
                person("w", "가", 3_600, working = true, sinceAgo = 4_800),
                person("s", "나", 3_600, working = true, stale = true),
                person("r", "다", 3_600),
            ),
        )
        val byID = h.ranking.associateBy { it.row.id }
        assertEquals("근무 중 · 1시간 20분째" to GroupRankStatusKind.Working, GroupHomeRules.status(byID.getValue("w").row))
        assertEquals("연결 끊김" to GroupRankStatusKind.Stale, GroupHomeRules.status(byID.getValue("s").row))
        assertEquals("쉬는 중" to GroupRankStatusKind.Resting, GroupHomeRules.status(byID.getValue("r").row))
    }

    @Test
    fun infoLineWords() {
        assertEquals("6명 · 공개", GroupHomeText.infoLine(6, isPublic = true, adminManaged = false))
        assertEquals("6명 · 비공개", GroupHomeText.infoLine(6, isPublic = false, adminManaged = false))
        assertEquals("64명 · 운영자 관리", GroupHomeText.infoLine(64, isPublic = true, adminManaged = true))
        assertEquals("/ 목표 40시간", GroupHomeText.goalSuffix(40))
        assertNull(GroupHomeText.goalSuffix(null))
    }
}
