// 계약: .claude/group-game-limit-1207/CONTRACT-GGL.md §7 · 대표 #d_LzkrZT0yEu8U "막힌 게임 미션은 잠긴 채로 두고 그 루비는 못 받게 하기"
// 〔판 14 · 그룹 게임 잠그기〕 일일 미션의 막힌 줄: 자물쇠 + 까닭 · [받기] 없음 · 진행 그대로 · 받을 수(배지 · 모두 받기)에서 빠짐 · 받은 줄은 그대로.
package com.yehsung.aingcheck.core.stores.me

import com.yehsung.aingcheck.core.rules.achievements.DailyMissionStatus
import com.yehsung.aingcheck.core.rules.groupgames.GameBlockText
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class MeDailyMissionBlockTest {
    private val status = MeFixtures.fixture("_me/rpc.achievements_status.json")
    private val named = "막기 시험 하나 그룹이 막아 둔 게임이에요"

    /** 서버 켜짐 모양: 오목(채움 · 안 받음) · 체스(진행 중) · 플래피(받음) 줄이 막힘. 서버 합계는 막힌 줄을 뺀 값. */
    private fun blocked(keys: Set<String>): String {
        val top = Json.parseToJsonElement(status).jsonObject.toMutableMap()
        val daily = top.getValue("daily").jsonObject.toMutableMap()
        daily["missions"] = JsonArray(daily.getValue("missions").jsonArray.map { m ->
            val o = m.jsonObject
            JsonObject(o + ("blocked" to JsonPrimitive(o.getValue("key").jsonPrimitive.content in keys)))
        })
        daily["claimable_count"] = JsonPrimitive(1)
        daily["claimable_ruby"] = JsonPrimitive(5)
        top["daily"] = JsonObject(daily)
        return JsonObject(top).toString()
    }

    // 없으면: 막힌 게임의 [받기]가 서서 눌러도 루비가 안 들어오거나(서버가 빼고 줌) · '모두 받기' · 배지가 막힌 줄까지 센다.
    @Test
    fun blockedRowsAreNotClaimableAndAskNothing() = runTest {
        val body = blocked(setOf("daily_gomoku", "daily_chess", "daily_flappy"))
        val h = MeHarness(this) { r -> if (r.rpcName == "achievements_status") MeReply.Json(body) else null }
        h.signIn()
        h.store.launch { h.store.loadAchievements() }
        advanceUntilIdle()
        assertEquals(1, h.store.dailyMissionClaimableCount, "타이밍 바 하나(오목은 막힘)")
        assertEquals(5L, h.store.dailyMissionClaimableRuby)
        val section = assertIs<MeDailyMissionSection.Loaded>(h.store.dailyMissionSection)
        assertFalse(section.showsClaimAll, "받을 것이 하나 — 모두 받기 없음")
        h.store.claimDailyMission("daily_gomoku")
        advanceUntilIdle()
        assertEquals(0, h.server.count("daily_mission_claim"), "막힌 줄은 부르지 않는다")
        h.assertClean()
    }

    // 없으면: 줄이 잠긴 표시 없이 '1/1'만 보여 왜 못 받는지 모르거나 · 막히기 전에 받은 줄이 잠금으로 바뀌어 받은 표시가 사라진다.
    @Test
    fun rowContentLocksWithTheReasonButKeepsProgressAndClaimedRows() {
        val daily = DailyMissionStatus.decodeOrNull(Json.parseToJsonElement(blocked(setOf("daily_gomoku", "daily_chess", "daily_flappy"))).jsonObject.getValue("daily"))!!
        val gomoku = MeDailyMissionRowContent.make(daily.mission("daily_gomoku")!!, blockReason = named)
        assertTrue(gomoku.locked)
        assertEquals(MeText.lockedMissionIcon, gomoku.icon)
        assertNull(gomoku.claimAmount)
        assertEquals("1/1", gomoku.progress)
        assertEquals(named, gomoku.caption)
        assertTrue(gomoku.accessibilityLabel.endsWith(named))

        val chess = MeDailyMissionRowContent.make(daily.mission("daily_chess")!!)
        assertEquals("0/1", chess.progress)
        assertEquals(GameBlockText.blockedFallback, chess.caption, "이름을 모르면 이름 없는 한 줄")

        val flappy = MeDailyMissionRowContent.make(daily.mission("daily_flappy")!!, blockReason = named)
        assertFalse(flappy.locked, "막히기 전에 받은 줄은 '받음' 그대로")
        assertTrue(flappy.isClaimed)

        val timing = MeDailyMissionRowContent.make(daily.mission("daily_timing_bar")!!)
        assertFalse(timing.locked)
        assertEquals(5L, timing.claimAmount, "기준선: 막히지 않은 채운 줄은 [받기]")

        // 날을 넘겨도(새 날의 모양) 막힘은 남는다 — 자정 뒤 첫 응답 전까지 [받기]가 잠깐 서지 않게.
        assertTrue(daily.mission("daily_gomoku")!!.freshForNewDay.blocked)
        assertTrue(daily.merged(daily).mission("daily_gomoku")!!.blocked)
    }

    // 없으면: 스위치가 꺼진 서버(칸 없음)에서 무엇이 바뀌어 보인다.
    @Test
    fun withoutTheFieldNothingChanges() {
        val daily = DailyMissionStatus.decodeOrNull(Json.parseToJsonElement(status).jsonObject.getValue("daily"))!!
        assertEquals(listOf(false), daily.missions.map { it.blocked }.distinct())
        assertEquals(2, daily.claimableCount(null))
    }
}
