// 원본: Tests/CheckTests/WorkTimerStoreEventMissionTests.swift(맥 0.4.0 — 이벤트 줄 거르기 · 받기 어휘 · 배지) · 서버 초안 xmas-aing/reindeer-server/NOTES.md
package com.yehsung.aingcheck.core.stores.me

import com.yehsung.aingcheck.core.rules.achievements.EventMission
import com.yehsung.aingcheck.core.rules.achievements.EventMissionCopy
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * 판 13 A01 — 크리스마스 근무 미션(순록 아잉이) 스토어. 조회는 도전 미션 박자(`achievements_status`)에 같이 오고, 받기는
 * `event_mission_claim(p_key, p_protocol)` 이다. 그릴 수 있는 캐릭터의 줄만 세우고, 받을 줄 수를 미션 배지에 더한다.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class MeEventMissionTest {
    private val base = MeFixtures.fixture("_me/rpc.achievements_status.json")

    /** 판 13 Android 그림(번호 12) — 판 9 집합 + 순록. */
    private val v13 = MeFixtures.allPortraits + setOf(
        "aing_isul", "aing_pepero", "aing_hwoo", "aing_ruby", "aing_dev", "aing_busan", "aing_seoul", "aing_santa", "aing_reindeer",
    )

    private val key = "xmas2026_work20"

    private fun item(progress: Long, achieved: Boolean, claimed: Boolean = false, state: String = "open"): JsonElement = Json.parseToJsonElement(
        """{"key":"$key","character_id":"aing_reindeer","title":"크리스마스 근무 미션","subtitle":"12월 14일~25일에 20시간 근무하기",""" +
            """"target_seconds":72000,"progress_seconds":$progress,"starts_at":"2026-12-14T00:00:00+09:00","ends_at":"2026-12-26T00:00:00+09:00",""" +
            """"claim_until":"2027-01-01T00:00:00+09:00","state":"$state","achieved":$achieved,"claimed":$claimed,"sort":10}""",
    )

    private fun withEvents(json: String, vararg items: JsonElement, extra: Map<String, JsonElement> = emptyMap()): String {
        val top = Json.parseToJsonElement(json).jsonObject.toMutableMap()
        top["event_missions"] = JsonArray(items.toList())
        top.putAll(extra)
        return JsonObject(top).toString()
    }

    private val claimable get() = withEvents(base, item(72_000, achieved = true))

    private fun claimReply(word: String, vararg items: JsonElement, claimedNow: Boolean = false): String = withEvents(
        base, *items,
        extra = buildMap {
            put("status", JsonPrimitive(word))
            put(
                "claimed_now",
                if (claimedNow) Json.parseToJsonElement("""[{"key":"$key","title":"크리스마스 근무 미션","character_id":"aing_reindeer"}]""") else JsonArray(emptyList()),
            )
            if (word == "needs_update") put("min_protocol", JsonPrimitive(12))
        },
    )

    private fun protocolOf(body: String): Long? = Json.parseToJsonElement(body).jsonObject["p_protocol"]?.jsonPrimitive?.content?.toLong()

    private fun harness(scope: kotlinx.coroutines.test.TestScope, drawable: Set<String> = v13, status: String = claimable, claim: () -> MeReply) =
        MeHarness(scope, drawable = drawable) { r ->
            when (r.rpcName) {
                "achievements_status" -> MeReply.Json(status)
                "event_mission_claim" -> claim()
                "shop_state" -> MeReply.Json("""{"ruby_balance":30,"characters":[]}""")
                else -> null
            }
        }

    @Test
    fun theRowStandsOnlyWhenTheBuildCanDrawTheCharacterAndCountsOnTheBadge() = runTest {
        val plain = harness(this, status = base) { MeReply.serverDown }
        plain.signIn()
        plain.store.launch { plain.store.loadAchievements() }
        advanceUntilIdle()
        val baseline = plain.store.missionClaimableCount
        assertEquals(emptyList(), plain.store.eventMissionRows, "이벤트 키가 없는 서버 = 줄 없음")

        val h = harness(this) { MeReply.serverDown }
        h.signIn()
        h.store.launch { h.store.loadAchievements() }
        advanceUntilIdle()
        assertEquals(listOf(key), h.store.eventMissionRows.map { it.key })
        assertEquals(EventMission.RowState.claimable, h.store.eventMissionRows.single().rowState)
        assertEquals(1, h.store.eventMissionClaimableCount)
        assertEquals(baseline + 1, h.store.missionClaimableCount, "배지 · 머리 문구에 받을 이벤트 줄을 더한다")
        assertTrue(h.store.showsMissionsRow)

        // 순록 초상이 없는 빌드(번호 11) — 서버는 능력 번호를 안 받는 조회라 같은 줄을 준다. 날것의 id · 빈 초상 줄 · needs_update 만 받는 [받기]를 세우지 않는다.
        val old = harness(this, drawable = v13 - "aing_reindeer") { MeReply.serverDown }
        old.signIn()
        old.store.launch { old.store.loadAchievements() }
        advanceUntilIdle()
        assertEquals(emptyList(), old.store.eventMissionRows, "그릴 수 없는 캐릭터의 줄")
        assertEquals(baseline, old.store.missionClaimableCount, "배지에도 안 더한다")
        h.assertClean()
        old.assertClean()
    }

    @Test
    fun okClaimsWithProtocolTwelveMarksTheRowAndRereadsTheShop() = runTest {
        val h = harness(this) { MeReply.Json(claimReply("ok", item(72_000, achieved = true, claimed = true), claimedNow = true)) }
        h.signIn()
        h.store.launch { h.store.loadAchievements() }
        advanceUntilIdle()
        val shopBefore = h.server.count("shop_state")
        h.store.claimEventMission(key)
        h.store.claimEventMission(key) // 두 번 눌러도 한 번
        advanceUntilIdle()
        assertEquals(1, h.server.count("event_mission_claim"), "같은 줄은 한 번에 하나")
        val body = h.server.bodies("event_mission_claim").single()
        assertEquals(12L, protocolOf(body), "순록까지 그릴 수 있는 빌드 = 번호 12(서버 min_protocol 12)")
        assertTrue(body.contains("\"p_key\":\"$key\""), body)
        assertEquals(EventMission.RowState.claimed, h.store.eventMissionRows.single().rowState)
        assertEquals("순록 아잉이를 받았어요! [캐릭터]에서 입어 보세요", h.store.eventMissionNotice)
        assertNull(h.store.eventMissionClaimFailure(key))
        assertEquals(shopBefore + 1, h.server.count("shop_state"), "보유는 서버가 말한다 — 상점 상태를 다시 읽는다")
        assertFalse(h.store.isClaimingEventMission(key))

        h.store.clearMissionClaimFailures()
        assertNull(h.store.eventMissionNotice, "미션 화면을 떠나면 안내줄도 내린다")
        h.assertClean()
    }

    @Test
    fun refusalsSpeakInTheRowAndTheButtonStays() = runTest {
        var reply: MeReply = MeReply.Json(claimReply("needs_update", item(72_000, achieved = true)))
        val h = harness(this) { reply }
        h.signIn()
        h.store.launch { h.store.loadAchievements() }
        advanceUntilIdle()
        h.store.claimEventMission(key)
        advanceUntilIdle()
        assertEquals(EventMissionCopy.needsUpdate, h.store.eventMissionClaimFailure(key))
        assertEquals(EventMission.RowState.claimable, h.store.eventMissionRows.single().rowState, "[받기]는 그대로(다시 누르는 것이 재시도)")
        assertNull(h.store.eventMissionNotice, "줄이 있으면 줄이 말한다")

        reply = MeReply.serverDown
        h.store.claimEventMission(key)
        advanceUntilIdle()
        assertEquals(EventMissionCopy.claimFailed, h.store.eventMissionClaimFailure(key), "연결 실패 = 누적 줄과 같은 문장")

        reply = MeReply.Json(claimReply("already", item(72_000, achieved = true, claimed = true)))
        val shopBefore = h.server.count("shop_state")
        h.store.claimEventMission(key)
        advanceUntilIdle()
        assertNull(h.store.eventMissionClaimFailure(key), "이미 받음은 실패가 아니다 — 안내를 내린다")
        assertEquals(EventMission.RowState.claimed, h.store.eventMissionRows.single().rowState)
        assertEquals(shopBefore + 1, h.server.count("shop_state"), "다른 기기에서 받았다 — 이 폰의 상점 칸을 다시 읽는다")
        h.assertClean()
    }

    @Test
    fun aClosedAnswerWithoutTheRowSpeaksInTheNoticeLine() = runTest {
        val h = harness(this) { MeReply.Json(claimReply("closed")) }
        h.signIn()
        h.store.launch { h.store.loadAchievements() }
        advanceUntilIdle()
        h.store.claimEventMission(key)
        advanceUntilIdle()
        assertEquals(emptyList(), h.store.eventMissionRows, "받기 마감 뒤 서버는 빈 배열을 준다")
        assertEquals(EventMissionCopy.closed, h.store.eventMissionNotice, "줄이 사라졌으니 안내줄이 말한다")
        h.assertClean()
    }

    @Test
    fun aServerWithoutTheClaimFunctionFoldsOnlyTheEventRows() = runTest {
        val h = harness(this) { MeReply.missingFunction }
        h.signIn()
        h.store.launch { h.store.loadAchievements() }
        advanceUntilIdle()
        val cumulative = h.store.achievementClaimableCount
        h.store.claimEventMission(key)
        advanceUntilIdle()
        assertEquals(emptyList(), h.store.eventMissionRows, "이 서버엔 이벤트 받기가 없다 — 거짓 [받기]를 접는다")
        assertNull(h.store.eventMissionClaimFailure(key), "기능이 없는 것을 '받지 못했어요'로 말하지 않는다")
        assertTrue(h.store.achievementsAvailable, "누적 · 일일은 그대로")
        assertEquals(cumulative, h.store.achievementClaimableCount)
        h.assertClean()
    }

    @Test
    fun theLockedCellsTellTheReindeersOwnWay() = runTest {
        val h = harness(this) { MeReply.serverDown }
        h.signIn()
        assertTrue(h.store.isMissionLocked("aing_reindeer"))
        assertEquals("크리스마스 이벤트", h.store.missionLockedStatus("aing_reindeer").caption)
        // 시험 시계는 2026-09-17(기간 전) — 기간 중 글자.
        assertEquals("12/14~12/25 근무 20시간이면 받아요", h.store.missionLockedHint("aing_reindeer"))
        assertEquals("미션 보상", h.store.missionLockedStatus("aing_dev").caption, "개발 아잉이는 그대로")
        assertEquals("누적 미션 '누적 근무 100시간'을 채우면 받아요", h.store.missionLockedHint("aing_dev"))
    }
}
