// 원본: 맥 Sources/check/WorkTimerStoreSantaBoss.swift @ bdf194765 · 약속 .claude/xmas-game-1221/santa-web/BRIDGE.md §4 · 서버 README-1221 '앱 약속'
package com.yehsung.aingcheck.core.stores.me

import com.yehsung.aingcheck.core.rules.gacha.ShopWire
import com.yehsung.aingcheck.core.rules.santa.SantaBoss
import com.yehsung.aingcheck.core.rules.santa.SantaBossCopy
import com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchKeys
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * 산타 보스전(12-21 · 대표 #d_DsRR0MIxBrlY) 폰 스토어 — 입구 줄 · 능력 번호 15 · 시작 · 잡기 재시도 · 산타 잠긴 칸.
 *
 * 없으면 어떤 결함이 초록으로 지나가는가:
 *  · 판 화면이 없는 조립(Windows)이 15 를 말하거나 상태를 묻는다 → `noScreenNoRequestAndFourteen`.
 *  · 꺼진 스위치 · 업데이트 필요 · 기간 밖인데 줄이 선다 → `rowFollowsServerAndSwitch`.
 *  · 바탕을 넣기 전 서버(함수 없음)에 줄이 남는다 → `missingFunctionFoldsRow`.
 *  · 잡기 답이 끊기면 판이 사라진다(같은 표로 다시 안 보낸다) · 끝없이 보낸다 → `clearRetriesWithSameTokenTwice`.
 *  · 산타가 '선물 전용'으로 고르기에서 숨거나 '뽑기 전용'으로 선다 → `santaIsMissionLockedNotGift`.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class MeSantaBossTest {
    /** 판 16 Android 그림(번호 14) — 판 13 집합 + 눈사람. */
    private val v16 = MeFixtures.allPortraits + setOf(
        "aing_isul", "aing_pepero", "aing_hwoo", "aing_ruby", "aing_dev", "aing_busan", "aing_seoul", "aing_santa", "aing_reindeer", "aing_snowman",
    )

    private fun state(state: String = "open", off: Boolean = false, owned: Boolean = false, tries: Int = 2, needsUpdate: Boolean = false, extra: String = "") =
        """{"status":"ok","key":"xmas2026_santa","state":"$state","off":$off,"character_id":"aing_santa","starts_at":"2026-12-22T18:00:00+09:00",""" +
            """"ends_at":"2027-01-05T00:00:00+09:00","owned":$owned,"tries":$tries,"needs_update":$needsUpdate,"min_protocol":15,""" +
            """"server_now":"2026-12-23T10:11:12.345+09:00"$extra}"""

    private fun harness(scope: TestScope, screen: Boolean = true, route: (RecordedRequest) -> MeReply?) =
        MeHarness(scope, drawable = v16) { r ->
            route(r) ?: when (r.rpcName) {
                "achievements_status" -> MeReply.Json(MeFixtures.fixture("_me/rpc.achievements_status.json"))
                "shop_state" -> MeReply.Json("""{"ruby_balance":30,"characters":[]}""")
                else -> null
            }
        }.also { it.links.santaBoss = screen }

    private fun protocolOf(body: String): Int? = Json.parseToJsonElement(body).jsonObject["p_protocol"]?.jsonPrimitive?.content?.toInt()

    @Test
    fun noScreenNoRequestAndFourteen() = runTest {
        val h = harness(this, screen = false) { null }
        h.signIn()
        h.store.launch { h.store.loadAchievements() }
        advanceUntilIdle()
        assertEquals(0, h.server.count("event_boss_state"), "판 화면이 없는 조립은 묻지 않는다")
        assertNull(h.store.santaBossRow)
        var p = -1
        h.store.launch { p = h.store.shopProtocolVersion() }
        advanceUntilIdle()
        assertEquals(ShopWire.snowmanShowcaseProtocol, p, "화면이 없으면 14 에 머문다")
        h.assertClean()
    }

    @Test
    fun rowFollowsServerAndSwitch() = runTest {
        var reply = state()
        val h = harness(this) { r -> if (r.rpcName == "event_boss_state") MeReply.Json(reply) else null }
        h.signIn()
        h.store.launch { h.store.loadAchievements() }
        advanceUntilIdle()
        assertEquals(1, h.server.count("event_boss_state"), "도전 미션 박자에 한 번")
        assertEquals(ShopWire.santaBossProtocol, protocolOf(h.server.bodies("event_boss_state").single()), "보스전 화면이 있으면 15")
        assertEquals("""{"p_key":"xmas2026_santa","p_protocol":15}""", h.server.bodies("event_boss_state").single())
        val row = assertNotNull(h.store.santaBossRow)
        assertEquals(SantaBossRowModel(owned = false, until = "1월 4일까지"), row, "1월 5일 00:00 끝 = 1월 4일까지")

        h.links.switchedOff += GameSwitchKeys.santaBoss
        assertNull(h.store.santaBossRow, "스위치가 끄면 줄이 없다")
        h.links.switchedOff.clear()

        for (next in listOf(state(needsUpdate = true), state(off = true), state(state = "soon"), state(state = "ended"), state(state = "none"))) {
            reply = next
            h.store.refreshSantaBossState()
            advanceUntilIdle()
            assertNull(h.store.santaBossRow, next)
        }
        reply = state(owned = true)
        h.store.refreshSantaBossState()
        advanceUntilIdle()
        assertEquals(true, h.store.santaBossRow?.owned, "가진 뒤에도 줄은 남는다(부제만 바뀐다)")
        h.assertClean()
    }

    @Test
    fun missingFunctionFoldsRow() = runTest {
        var missing = false
        val h = harness(this) { r -> if (r.rpcName == "event_boss_state") (if (missing) MeReply.missingFunction else MeReply.Json(state())) else null }
        h.signIn()
        h.store.refreshSantaBossState()
        advanceUntilIdle()
        assertNotNull(h.store.santaBossRow)
        missing = true
        h.store.refreshSantaBossState()
        advanceUntilIdle()
        assertNull(h.store.santaBossState, "바탕 전 서버 — 줄을 접는다")
        h.assertClean()
    }

    @Test
    fun startGivesTokenAndFoldsFailures() = runTest {
        var reply = state(tries = 3, extra = ""","token":"t-1","expires_at":"2026-12-23T10:41:12+09:00"""")
        val h = harness(this) { r -> if (r.rpcName == "event_boss_start") MeReply.Json(reply) else null }
        h.signIn()
        var result: SantaBossStartResult? = null
        h.store.launch { result = h.store.santaBossStart() }
        advanceUntilIdle()
        assertEquals(SantaBossStartResult(ok = true, status = "ok", token = "t-1", tries = 3, owned = false), result)

        reply = state(extra = ""","status":"game_off"""").replace(""""status":"ok",""", "")
        h.store.launch { result = h.store.santaBossStart() }
        advanceUntilIdle()
        assertEquals(SantaBossStartResult.failure("game_off"), result)
        assertEquals(1, h.links.switchRefreshes, "game_off 면 스위치를 곧바로 다시 읽는다")

        reply = state().replace(""""status":"ok"""", """"status":"hidden"""")
        h.store.launch { result = h.store.santaBossStart() }
        advanceUntilIdle()
        assertEquals(SantaBossStartResult.failure("net"), result, "모르는 낱말 · 시작에 없는 낱말은 net")
        h.assertClean()
    }

    @Test
    fun clearRetriesWithSameTokenTwice() = runTest {
        var failures = 2
        val h = harness(this) { r ->
            if (r.rpcName == "event_boss_clear") {
                if (failures > 0) { failures -= 1; MeReply.Offline }
                // 첫 답이 유실된 뒤의 재시도 — 서버는 표를 이미 비웠다(bad_token) · 상태의 owned 는 참.
                else MeReply.Json(state(owned = true).replace(""""status":"ok"""", """"status":"bad_token""""))
            } else null
        }
        h.signIn()
        var result: SantaBossClearResult? = null
        h.store.launch { result = h.store.santaBossClear("t-9", mapOf("shots" to 80, "hits" to 61, "hearts" to 3, "client_ms" to 41230)) }
        advanceUntilIdle()
        assertEquals(SantaBossClearResult("bad_token", owned = true), result, "웹이 owned 로 '잡았어요'를 가린다")
        val bodies = h.server.bodies("event_boss_clear")
        assertEquals(3, bodies.size, "처음 + 두 번(1초 · 3초)")
        assertTrue(bodies.all { it == bodies.first() }, "같은 표 · 같은 본문")
        assertEquals("""{"p_key":"xmas2026_santa","p_protocol":15,"p_stats":{"client_ms":41230,"hearts":3,"hits":61,"shots":80},"p_token":"t-9"}""", bodies.first())
        assertEquals(1, h.server.count("shop_state"), "처음 가졌다 — 상점을 다시 읽는다")

        failures = 99
        h.store.launch { result = h.store.santaBossClear("t-10", emptyMap()) }
        advanceUntilIdle()
        assertEquals(SantaBossClearResult("net", owned = false), result, "끝내 못 받으면 net")
        assertEquals(6, h.server.count("event_boss_clear"), "두 번까지만 다시 보낸다")
        h.assertClean()
    }

    /** 〔판 20 · 12-23〕 잡기 답을 기다리는 사이 다른 사람이 로그인했다 — 앞 사람의 '잡았어요'도, 앞 사람의 표도 그 사람에게 가지 않는다. */
    @Test
    fun aLateClearNeverReachesTheNextPerson() = runTest {
        for (answered in listOf(true, false)) {
            val gate = kotlinx.coroutines.CompletableDeferred<Unit>()
            val h = harness(this) { r ->
                if (r.rpcName == "event_boss_clear") MeReply.Gate(gate, if (answered) MeReply.Json(state(owned = true)) else MeReply.Json("{}", status = 503)) else null
            }
            h.sessionStore.onSignedOut = { h.store.reset() }
            h.signIn("user-1")
            runCurrent()
            var got: SantaBossClearResult? = null
            h.store.santaBossClearDetached("tok", emptyMap()) { got = it }
            runCurrent()
            assertEquals(1, h.server.count("event_boss_clear"), "기준선: 잡기가 나갔다")
            h.sessionStore.expireSession()
            runCurrent()
            h.signIn("user-2")
            runCurrent()
            gate.complete(Unit)
            advanceUntilIdle()
            assertEquals(1, h.server.count("event_boss_clear"), "다음 사람의 이름으로 다시 보냈다")
            assertFalse(h.store.santaBossState?.owned ?: false, "앞 사람의 잡음이 다음 사람에게 보인다")
            assertFalse(got?.owned ?: false)
        }
    }

    /**
     * 〔12-22 입력 연결 검토 C1〕 잡기는 판 화면보다 오래 산다 — 잡자마자 연결이 느려 첫 요청이 실패하고 그 사이 화면을 닫아도 재시도까지 끝까지 간다.
     * 기준선: 화면 범위에서 바로 부르면(옛 길) 닫는 순간 재시도가 취소돼 잡은 산타가 서버에 안 남는다.
     */
    @Test
    fun clearOutlivesTheScreen() = runTest {
        var failNext = true
        val h = harness(this) { r ->
            if (r.rpcName == "event_boss_clear") {
                if (failNext) { failNext = false; MeReply.Offline } else MeReply.Json(state(owned = true))
            } else null
        }
        h.signIn()

        // 기준선 — 화면 범위에서 바로 부른 잡기는 화면이 닫히면 재시도 전에 끊긴다.
        val oldScreen = Job()
        CoroutineScope(coroutineContext + oldScreen).launch { h.store.santaBossClear("t-old", emptyMap()) }
        runCurrent()
        assertEquals(1, h.server.count("event_boss_clear"), "첫 요청은 나갔다(실패)")
        oldScreen.cancel()
        advanceUntilIdle()
        assertEquals(1, h.server.count("event_boss_clear"), "기준선: 화면 범위는 닫는 순간 재시도가 사라진다")
        assertFalse(h.store.santaBossState?.owned ?: false)

        // 고친 길 — 스토어 수명. 같은 상황(첫 요청 실패 → 화면 닫힘)에서도 1초 뒤 재시도가 나가 서버에 남는다.
        failNext = true
        var result: SantaBossClearResult? = null
        val screen = Job()
        CoroutineScope(coroutineContext + screen).launch { h.store.santaBossClearDetached("t-9", mapOf("hits" to 60)) { result = it } }
        runCurrent()
        assertEquals(2, h.server.count("event_boss_clear"))
        screen.cancel()
        advanceUntilIdle()
        assertEquals(3, h.server.count("event_boss_clear"), "닫은 뒤에도 재시도가 나갔다")
        assertEquals(SantaBossClearResult("ok", owned = true), result)
        assertTrue(h.store.santaBossState?.owned == true, "잡은 산타가 서버 · 상태에 남는다")
        h.assertClean()
    }

    @Test
    fun santaIsMissionLockedNotGift() = runTest {
        val h = harness(this) { null }
        assertTrue(h.store.isMissionLocked("aing_santa"))
        assertFalse(h.store.isGiftOnly("aing_santa"), "미션 보상을 먼저 가른다 — 고르기에서 숨지 않는다")
        assertFalse(h.store.isGachaOnly("aing_santa"), "뽑기 전용이 아니다")
        val status = h.store.missionLockedStatus("aing_santa")
        assertEquals(MeCharacterTileStatus.MissionLocked(SantaBossCopy.lockedCaption, SantaBossCopy.lockedHint), status)
        assertEquals("산타 보스를 잡으면 받아요", h.store.missionLockedHint("aing_santa"))
        // 다른 선물 전용은 그대로.
        assertTrue(h.store.isGiftOnly("aing_isul"))
    }

    /**
     * 앱을 켜 둔 채 행사가 끝났다(서버가 앞서 말한 '열림'이 남아 있다) — 상점 · 고르기의 잠긴 산타 칸이 '잡으면 받아요'라고 하지 않고 [도전]도 안 선다.
     * 빨강 만들기: `CharacterCatalog.missionRewardLockedHint` 의 산타 줄을 `SantaBossCopy.lockedHint` 로, 또는 `offersSantaPlayInShop` 의 날짜 조건을 뺀다.
     */
    @Test
    fun lockedSantaStopsPromisingAfterTheEvent() = runTest {
        val h = harness(this) { r -> if (r.rpcName == "event_boss_state") MeReply.Json(state()) else null }
        h.signIn()
        h.store.refreshSantaBossState()
        h.store.launch { h.store.loadShop() }
        advanceUntilIdle()
        fun secondsLeft() = SantaBoss.endsAt.timeIntervalSince1970 - h.clock.now().timeIntervalSince1970
        fun shopLine(): String? { h.store.selectShopItem(SantaBoss.characterID); return h.store.shopNotice }
        fun pickerLine(): String? { h.store.chooseCharacter(SantaBoss.characterID); return h.store.characterNotice }

        advanceTimeBy((secondsLeft() * 1000).toLong() - 60_000)
        assertEquals("산타 보스를 잡으면 받아요", shopLine(), "끝나기 1분 전")
        assertEquals("산타 보스를 잡으면 받아요", pickerLine())
        assertTrue(h.store.offersSantaPlayInShop)

        advanceTimeBy(120_000)
        assertNotNull(h.store.santaBossRow, "기준선: 앞서 읽은 '열림'은 그대로다")
        assertEquals("2026 크리스마스 이벤트 보상이에요", shopLine(), "끝난 뒤")
        assertEquals("2026 크리스마스 이벤트 보상이에요", pickerLine())
        assertEquals(MeCharacterTileStatus.MissionLocked("산타 보스전", "2026 크리스마스 이벤트 보상이에요"), h.store.missionLockedStatus(SantaBoss.characterID))
        assertFalse(h.store.offersSantaPlayInShop, "'보상이에요' 옆에 [도전]이 서지 않는다")
        h.assertClean()
    }
}
