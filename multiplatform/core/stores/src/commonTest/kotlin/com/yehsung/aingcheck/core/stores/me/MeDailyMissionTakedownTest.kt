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

    private fun withYutTug(): String {
        val top = Json.parseToJsonElement(status).jsonObject.toMutableMap()
        val daily = top.getValue("daily").jsonObject.toMutableMap()
        daily["missions"] = JsonArray(
            daily.getValue("missions").jsonArray + mission("daily_yut", "yut", "아잉 윷놀이 한 판 하기", 200) + mission("daily_tug", "tug", "아잉 줄다리기 한 판 하기", 210),
        )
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
        assertFalse(rows.any { it.game == "yut" || it.game == "tug" }, "내린 게임 미션 줄: ${rows.map { it.key }}")
        assertTrue(rows.isNotEmpty())
        assertEquals(plain.store.dailyMissionClaimableCount, withThem.store.dailyMissionClaimableCount, "받을 수에 내린 게임 줄이 들어갔다")
        assertEquals(plain.store.dailyMissionClaimableRuby, withThem.store.dailyMissionClaimableRuby)
        assertEquals(assertIs<MeDailyMissionSection.Loaded>(plain.store.dailyMissionSection).rows.map { it.key }, rows.map { it.key })
    }
}
