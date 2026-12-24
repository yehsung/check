// 원본: Tests/CheckMobileKitTests/V1032RewardBoxTests.swift @ f4f3281ee(폰 1.0.32)
package com.yehsung.aingcheck.core.stores.me

import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** 판 22 — 받을 보상을 미션 화면 맨 위 한 칸으로 모으기(대표 #d_zQiE4fInhgTI). */
@OptIn(ExperimentalCoroutinesApi::class)
class V22RewardBoxTest {
    private val order = listOf("daily", "weekly", "ruby", "character", "event")

    /** 받은 것을 기억하는 흉내 서버. [failing] 에 든 받기는 500, [gates] 에 든 받기는 문이 열릴 때까지 답을 쥔다. */
    private inner class Server(val has: Set<String> = order.toSet(), var failing: Set<String> = emptySet(), val gates: Map<String, CompletableDeferred<Unit>> = emptyMap()) {
        private val got = mutableSetOf<String>()
        val claims = mutableListOf<String>()
        var shopReads = 0

        private val dailyKeys = listOf("daily_timing_bar", "daily_gomoku")

        /** 데모 응답에서 받을 것을 이 장면의 것으로만 남긴다. */
        private fun status(extra: Map<String, JsonElement> = emptyMap()): String {
            fun rows(list: JsonElement, kind: String, keys: List<String>) = JsonArray(
                list.jsonArray.map { row ->
                    val o = row.jsonObject
                    val mine = o.getValue("key").jsonPrimitive.content in keys && kind in has
                    val achieved = mine || o.getValue("claimed").jsonPrimitive.content == "true"
                    val claimed = if (mine) kind in got else achieved
                    JsonObject(o + mapOf("achieved" to JsonPrimitive(achieved), "claimed" to JsonPrimitive(claimed)))
                },
            )
            val base = Json.parseToJsonElement(MeFixtures.fixture("_me/rpc.achievements_status.json")).jsonObject
            val daily = base.getValue("daily").jsonObject
            val character = """{"key":"work100","character_id":"aing_dev","title":"누적 근무 100시간","detail":"","target":100,"progress":100,"achieved":true,"claimed":${"character" in got},"sort":900}"""
            val event = """{"key":"xmas2026_work20","character_id":"aing_reindeer","title":"크리스마스 근무 미션","subtitle":"","target_seconds":72000,"progress_seconds":72000,""" +
                """"starts_at":"2026-12-14T00:00:00+09:00","ends_at":"2026-12-26T00:00:00+09:00","claim_until":"2027-01-01T00:00:00+09:00","state":"open","achieved":true,"claimed":${"event" in got},"sort":10}"""
            return JsonObject(
                base + mapOf(
                    "missions" to rows(base.getValue("missions"), "ruby", listOf("todo3")),
                    "daily" to JsonObject(daily + ("missions" to rows(daily.getValue("missions"), "daily", dailyKeys))),
                    "character_missions" to Json.parseToJsonElement(if ("character" in has) "[$character]" else "[]"),
                    "event_missions" to Json.parseToJsonElement(if ("event" in has) "[$event]" else "[]"),
                ) + extra,
            ).toString()
        }

        private fun weekly(claim: Boolean): String =
            if (claim || "weekly" !in has || "weekly" in got) MeFixtures.fixture("_me/rpc.weekly_work_claim.json").let { if (claim) it else it.replace(Regex("\"claimed_now\": \\[[^\\]]*]"), "\"claimed_now\": []") }
            else MeFixtures.fixture("_me/rpc.weekly_work_status.json")

        private fun claim(kind: String, body: () -> String): MeReply {
            claims += kind
            if (kind in failing) return MeReply.Json("""{"message":"nope"}""", 500)
            got += kind
            val reply = MeReply.Json(body())
            return gates[kind]?.let { MeReply.Gate(it, reply) } ?: reply
        }

        private fun now(json: String) = mapOf("claimed_now" to Json.parseToJsonElement(json))

        fun answer(rpc: String?): MeReply? = when (rpc) {
            "achievements_status" -> MeReply.Json(status())
            "weekly_work_status" -> MeReply.Json(weekly(claim = false))
            "shop_state" -> { shopReads += 1; MeReply.Json("""{"ruby_balance":1000,"characters":[]}""") }
            "daily_mission_claim" -> claim("daily") { status(now("""[{"key":"daily_timing_bar","title":"가","reward":5},{"key":"daily_gomoku","title":"나","reward":5}]""")) }
            "weekly_work_claim" -> claim("weekly") { weekly(claim = true) }
            "achievement_claim" -> claim("ruby") { status(now("""[{"key":"todo3","title":"다","reward":20}]""")) }
            "achievement_character_claim" -> claim("character") { status(now("""[{"key":"work100","title":"라","character_id":"aing_dev"}]""") + ("status" to JsonPrimitive("ok"))) }
            "event_mission_claim" -> claim("event") { status(now("""[{"key":"xmas2026_work20","title":"마","character_id":"aing_reindeer"}]""") + ("status" to JsonPrimitive("ok"))) }
            else -> null
        }
    }

    private fun TestScope.loaded(server: Server): MeHarness {
        val h = MeHarness(this, drawable = MeFixtures.allPortraits + setOf("aing_dev", "aing_reindeer")) { server.answer(it.rpcName) }
        h.signIn()
        h.store.launch { h.store.loadAchievements() }
        h.store.launch { h.store.loadWeeklyWork() }
        advanceUntilIdle()
        h.store.missionsPageDidAppear()
        return h
    }

    // MARK: 무엇이 서는가

    @Test
    fun oneRowPerCharacterAndOneRowForAllTheRubies() = runTest {
        val h = loaded(Server())
        val box = assertNotNull(h.store.rewardBox)
        assertEquals(h.store.missionClaimableCount, box.count, "탭 배지와 같은 수")
        assertEquals(7, box.count, "일일 둘 · 이번 주 근무 두 칸 · 누적 하나 · 캐릭터 하나 · 이벤트 하나")
        assertEquals(listOf("aing_reindeer", "aing_dev"), box.characters.map { it.characterID })
        assertEquals(listOf("크리스마스 근무 미션", "누적 근무 100시간"), box.characters.map { it.missionTitle })
        assertEquals(MeRewardBox.Ruby(100, "타이밍 바 한 판 하기", 4), box.ruby, "첫 이름은 먼저 받는 것")
        assertEquals("타이밍 바 한 판 하기 외 4개", box.ruby?.detail)
        assertTrue(box.showsClaimAll)
        assertEquals("받을 보상 7개, 모두 받기, 루비 100개와 캐릭터 2개", MeRewardBoxText.claimAllAccessibility(box))
        h.assertClean()
    }

    @Test
    fun claimAllStandsOnlyForTwoOrMoreRows() {
        fun part(title: String, amount: Long, pieces: Int = 1) = MeRewardBox.RubyPart(title, amount, pieces)
        val one = MeRewardBox.make(4, emptyList(), listOf(part("가", 5), part("나", 5), part("이번 주 근무", 70, 2)))
        assertEquals(false, one?.showsClaimAll, "루비 넷도 한 줄이다")
        assertEquals(MeRewardBox.Ruby(80, "가", 3), one?.ruby)
        assertEquals("가", MeRewardBox.make(1, emptyList(), listOf(part("가", 5)))?.ruby?.detail)
        assertNull(MeRewardBox.make(0, emptyList(), emptyList()))
    }

    @Test
    fun nothingToClaimMeansNoBox() = runTest {
        val server = Server(has = emptySet())
        val h = loaded(server)
        assertEquals(0, h.store.missionClaimableCount)
        assertNull(h.store.rewardBox)
        h.store.claimReward(MeRewardClaim.All)
        advanceUntilIdle()
        assertNull(h.store.rewardClaimRunning)
        assertEquals(emptyList(), server.claims)
    }

    // MARK: 받기

    @Test
    fun claimAllGoesInOrderOnceEachAndCelebratesOnce() = runTest {
        val server = Server()
        val h = loaded(server)
        val shop = server.shopReads
        h.store.claimReward(MeRewardClaim.All)
        h.store.claimReward(MeRewardClaim.All)
        h.store.claimReward(MeRewardClaim.Ruby)
        assertEquals(MeRewardClaim.All, h.store.rewardClaimRunning)
        advanceUntilIdle()
        assertEquals(order, server.claims)
        assertEquals(1, h.store.missionClaimBurstSerial, "진동은 한 번")
        assertEquals(1, h.store.missionClaimBursts.size)
        assertEquals(100L, h.store.rewardBoxBurst?.amount)
        assertEquals(1, server.shopReads - shop, "상점은 끝나고 한 번만 읽는다")
        assertNull(h.store.rewardClaimRunning)
        assertNull(h.store.rewardBox)
        assertEquals(0, h.store.missionClaimableCount)
        h.assertClean()
    }

    /** 하나가 안 돼도 이어 받는다 · 안 된 줄만 실패 글과 함께 남는다 · 다시 누르면 그것만 받는다. */
    @Test
    fun oneFailureDoesNotStopTheRest() = runTest {
        for (kind in order) {
            val server = Server(failing = setOf(kind))
            val h = loaded(server)
            h.store.claimReward(MeRewardClaim.All)
            advanceUntilIdle()
            assertEquals(order, server.claims, kind)
            val box = assertNotNull(h.store.rewardBox, kind)
            assertFalse(box.showsClaimAll, "안 된 것 하나만 남아야 한다($kind): $box")
            val row = box.characters.firstOrNull()
            if (row != null) {
                assertNotNull(h.store.rewardFailure(row), kind)
                assertNull(box.ruby, kind)
            } else {
                assertEquals(MeText.claimFailed, h.store.rubyRewardFailure, kind)
            }
            server.failing = emptySet()
            h.store.claimReward(row?.let { MeRewardClaim.Character(it.id) } ?: MeRewardClaim.Ruby)
            advanceUntilIdle()
            assertEquals(order + kind, server.claims, kind)
            assertNull(h.store.rewardBox, kind)
        }
    }

    @Test
    fun aSingleRowClaimsOnlyItself() = runTest {
        val server = Server()
        val h = loaded(server)
        h.store.claimReward(MeRewardClaim.Ruby)
        advanceUntilIdle()
        assertEquals(listOf("daily", "weekly", "ruby"), server.claims)
        val event = h.store.rewardBox!!.characters.first { it.source == MeRewardBox.Source.event }
        h.store.claimReward(MeRewardClaim.Character(event.id))
        advanceUntilIdle()
        assertEquals(listOf("daily", "weekly", "ruby", "event"), server.claims)
        assertEquals(2, h.store.missionClaimBurstSerial, "캐릭터만 받아도 진동은 한 번")
        assertEquals(listOf("aing_dev"), h.store.rewardBox?.characters?.map { it.characterID })
    }

    /** 자정을 넘겼으면 일일은 보내지 않고 새 날을 묻는다 — 나머지는 이어 받는다. */
    @Test
    fun afterMidnightTheDailyClaimIsSkipped() = runTest {
        val server = Server()
        val h = loaded(server)
        testScheduler.advanceTimeBy((1_789_657_200_000L - 1_789_621_500_000L) + 1_000)
        assertEquals(90L, h.store.rewardBox?.ruby?.total, "어제 일일이 루비 합에 남았다")
        h.store.claimReward(MeRewardClaim.All)
        advanceUntilIdle()
        assertEquals(order - "daily", server.claims)
    }

    @Test
    fun leavingThePageMovesTheRewardsQuietly() = runTest {
        val h = loaded(Server())
        h.store.claimReward(MeRewardClaim.All)
        h.store.missionsPageDidDisappear()
        advanceUntilIdle()
        assertEquals(0, h.store.missionClaimableCount)
        assertTrue(h.store.missionClaimBursts.isEmpty())
        assertEquals(0, h.store.missionClaimBurstSerial)
    }

    /** 받는 중에 로그아웃하면 남은 받기를 다음 사람 이름으로 보내지 않고, 다음 사람의 단추도 잠겨 있지 않다. */
    @Test
    fun signingOutInTheMiddleStopsTheRest() = runTest {
        val gate = CompletableDeferred<Unit>()
        val server = Server(gates = mapOf("daily" to gate))
        val h = loaded(server)
        h.store.claimReward(MeRewardClaim.All)
        runCurrent()
        assertEquals(listOf("daily"), server.claims, "전제: 첫 받기가 답을 기다린다")
        h.sessionStore.signOut()
        h.signIn("user-2") // reset() 보다 다음 로그인이 먼저 온 가장 나쁜 차례
        gate.complete(Unit)
        advanceUntilIdle()
        assertEquals(listOf("daily"), server.claims, "앞 사람이 누른 받기가 다음 사람 이름으로 이어졌다")
        h.store.reset()
        assertNull(h.store.rewardClaimRunning)
        assertNull(h.store.rewardTally)
    }

    @Test
    fun copyMatchesIPhone() {
        assertEquals("모두 받기", MeText.claimAllButton)
        assertEquals("받을 보상", MeRewardBoxText.title)
        assertEquals("루비 305개", MeRewardBoxText.ruby(305))
    }
}
