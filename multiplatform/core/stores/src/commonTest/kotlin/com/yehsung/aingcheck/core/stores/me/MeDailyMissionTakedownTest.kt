// 원본: 없음 — 12-11 윷놀이 · 줄다리기 내림(대표 "이거 게임 빨리 내려 일단") · 총괄 #iamceo_Py7110vHpr0aQ4J4p4ueQQ.
// 서버가 두 미션 정의를 내렸어도(takedown-1209) 낡은 응답에 남을 수 있다 — 일일 미션 줄 · 받을 수 · 루비 · 배지에서 빠진다.
// 옛 동작이면 윷 · 줄다리기 줄이 '맥에서 할 수 있어요' 꼬리로 서고 받을 수가 2 늘어 빨강이 된다.
package com.yehsung.aingcheck.core.stores.me

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class MeDailyMissionTakedownTest {
    private val status = MeFixtures.fixture("_me/rpc.achievements_status.json")

    private fun mission(key: String, game: String, title: String, sort: Int) = Json.parseToJsonElement(
        """{"key":"$key","game":"$game","title":"$title","detail":"","reward":5,"target":1,"progress":1,"achieved":true,"claimed":false,"claimed_at_ms":null,"sort":$sort}""",
    )

    private fun withYutTug(): String = withExtra(
        mission("daily_yut", "yut", "아잉 윷놀이 한 판 하기", 200), mission("daily_tug", "tug", "아잉 줄다리기 한 판 하기", 210),
    )

    /** 〔12-12〕 새 게임 셋의 서버 줄(daily_mission_defs — daily_hill · daily_bump_soccer · daily_tank, 1:1 언덕 줄이 따로 올 때 daily_hill_duel). */
    private fun withNewThree(): String = withExtra(
        mission("daily_hill", "hill", "언덕 드라이브 한 판 하기", 36),
        mission("daily_hill_duel", "hill_duel", "1:1 언덕 드라이브 한 판 하기", 37),
        mission("daily_tank", "tank", "아잉 탱크 한 판 하기", 38),
        mission("daily_bump_soccer", "bump_soccer", "박치기 축구 한 판 하기", 39),
    )

    private fun withExtra(vararg extra: kotlinx.serialization.json.JsonElement): String {
        val top = Json.parseToJsonElement(status).jsonObject.toMutableMap()
        val daily = top.getValue("daily").jsonObject.toMutableMap()
        daily["missions"] = JsonArray(daily.getValue("missions").jsonArray + extra.toList())
        top["daily"] = JsonObject(daily)
        return JsonObject(top).toString()
    }

    private suspend fun kotlinx.coroutines.test.TestScope.load(body: String): MeHarness {
        val h = MeHarness(this) { r -> if (r.rpcName == "achievements_status") MeReply.Json(body) else null }
        h.signIn()
        h.store.launch { h.store.loadAchievements() }
        advanceUntilIdle()
        return h
    }

    @Test
    fun yutAndTugMissionRowsAreLeftOut() = runTest {
        val plain = load(status)
        val withThem = load(withYutTug())
        val rows = assertIs<MeDailyMissionSection.Loaded>(withThem.store.dailyMissionSection).rows
        // 〔12-18 다시 엶 · #d_uplcKyndgOiX〕 판 16 부터 윷 · 줄다리기 미션 줄은 다른 게임처럼 선다(서버가 줄을 올리는 날부터).
        assertTrue(rows.any { it.game == "yut" } && rows.any { it.game == "tug" }, "다시 연 게임 미션 줄이 없다: ${rows.map { it.key }}")
        assertTrue(rows.isNotEmpty())
        assertEquals((assertIs<MeDailyMissionSection.Loaded>(plain.store.dailyMissionSection).rows.map { it.key } + listOf("daily_yut", "daily_tug")).toSet(), rows.map { it.key }.toSet())
    }

    /**
     * 〔12-12 새 게임 셋 내림 · 대표 #d_gyqkKyZxfxXW〕 언덕 드라이브(혼자 · 1:1) · 아잉 탱크 · 박치기 축구 미션 줄도 없다 — 받을 수 · 루비 · 배지(받을 수)에서도.
     * 없으면(거르개가 셋을 모르면): 넷이 다 받을 수 있는 줄이라 받을 수가 4 · 루비가 20 늘어 빨강.
     */
    @Test
    fun theNewThreeMissionRowsAreLeftOut() = runTest {
        val plain = load(status)
        val withThem = load(withNewThree())
        val rows = assertIs<MeDailyMissionSection.Loaded>(withThem.store.dailyMissionSection).rows
        // 〔판 18〕 언덕은 다시 열었다(#d_I46mw2DgbD4Q) — 언덕 미션 줄은 선다(서버가 daily_hill 을 다시 올리는 날부터 온다). 남은 내림은 혼자 탱크 · 축구.
        val down = setOf("tank", "bump_soccer")
        assertFalse(rows.any { it.game in down }, "내린 게임 미션 줄: ${rows.map { it.key }}")
        assertTrue(rows.any { it.game == "hill" } && rows.any { it.game == "hill_duel" }, "다시 연 언덕 미션 줄이 안 섰다: ${rows.map { it.key }}")
        assertEquals(assertIs<MeDailyMissionSection.Loaded>(plain.store.dailyMissionSection).rows.map { it.key },
                     rows.map { it.key }.filterNot { it == "daily_hill" || it == "daily_hill_duel" })
        // 기준선: 응답에는 네 줄이 실제로 있다(거르개가 줄을 지운 것이지 응답이 비어 있던 게 아니다).
        val raw = withThem.store.achievements?.daily?.missions.orEmpty().map { it.game }
        assertTrue((down + setOf("hill", "hill_duel")).all { it in raw }, "시험 응답에 네 줄이 없다: $raw")
    }
}
