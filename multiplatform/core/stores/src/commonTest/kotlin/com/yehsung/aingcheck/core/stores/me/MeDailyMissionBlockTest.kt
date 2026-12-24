// 계약: .claude/group-game-limit-1207/CHANGE-1211-같은-그룹끼리만.md §5 '지운다'(일일 미션 자물쇠) · 대표 #d_HrSigZXx2cNw
// 〔판 14 · GGL v2〕 일일 미션은 그룹이 막지 않는다 — 옛 서버가 미션 줄에 `blocked` 를 붙여 보내도 읽지 않는다(자물쇠 · [받기] 빼기 없음).
// 앞 결정 #d_LzkrZT0yEu8U("막힌 게임 미션은 잠긴 채로")는 새 규칙이 대신한다.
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
import kotlin.test.assertNotEquals
import kotlin.test.assertNotNull

@OptIn(ExperimentalCoroutinesApi::class)
class MeDailyMissionBlockTest {
    private val status = MeFixtures.fixture("_me/rpc.achievements_status.json")

    /** v1 서버 켜짐 모양: 오목(채움 · 안 받음) · 체스(진행 중) · 플래피(받음) 줄에 `blocked: true`. */
    private fun withV1Blocked(keys: Set<String>): String {
        val top = Json.parseToJsonElement(status).jsonObject.toMutableMap()
        val daily = top.getValue("daily").jsonObject.toMutableMap()
        daily["missions"] = JsonArray(daily.getValue("missions").jsonArray.map { m ->
            val o = m.jsonObject
            JsonObject(o + ("blocked" to JsonPrimitive(o.getValue("key").jsonPrimitive.content in keys)))
        })
        top["daily"] = JsonObject(daily)
        return JsonObject(top).toString()
    }

    // 없으면(v1 이 남으면): 그룹장이 고른 게임의 미션 [받기]가 사라져 혼자 · 다른 그룹 사람과 한 판의 루비를 못 받는다.
    @Test
    fun anOldBlockedFieldLocksNothing() = runTest {
        val body = withV1Blocked(setOf("daily_gomoku", "daily_chess", "daily_flappy"))
        val h = MeHarness(this) { r -> if (r.rpcName == "achievements_status") MeReply.Json(body) else null }
        h.signIn()
        h.store.launch { h.store.loadAchievements() }
        advanceUntilIdle()
        val plain = DailyMissionStatus.decodeOrNull(Json.parseToJsonElement(status).jsonObject.getValue("daily"))!!
        assertEquals(plain.claimableCount(null), h.store.dailyMissionClaimableCount, "칸이 없을 때와 같은 받을 수")

        val daily = DailyMissionStatus.decodeOrNull(Json.parseToJsonElement(body).jsonObject.getValue("daily"))!!
        val gomoku = MeDailyMissionRowContent.make(daily.mission("daily_gomoku")!!)
        assertEquals(MeText.dailyMissionIcon(daily.mission("daily_gomoku")!!.game), gomoku.icon, "게임 기호 그대로(자물쇠 아님)")
        assertNotNull(gomoku.rewardChip, "채운 줄도 보상 글은 그대로")
        assertNotEquals(GameBlockText.blockedFallback, gomoku.caption)
        assertEquals(plain.mission("daily_gomoku")!!.isClaimable, daily.mission("daily_gomoku")!!.isClaimable)
    }
}
