// 계약: server-contract.md §1-8(token_usage_global · minigame_global · duel_rank_group · duel_rank_global) · §3-1 set_rank_visibility · my_account ·
//       §13-6 A(legacy 순위에 효과 없음) · §13-7(rank 여섯 · group = 옛 token_usage_public · minigame_public · duel_rank_group) (g1) ·
//       WBS WP-10 시험 '스위치 여섯 저장 길' · ◇ G01 전 400 함정(새 칸 이름을 기존 select 문자열에 넣지 않는다)
package com.yehsung.aingcheck.core.stores.me

import com.yehsung.aingcheck.core.session.app.AppConfig
import com.yehsung.aingcheck.core.stores.messages.Reply
import com.yehsung.aingcheck.core.stores.messages.StoreHarness
import com.yehsung.aingcheck.core.stores.rankings.RankSwitchesStore
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.core.wire.models.RankBoardKind
import com.yehsung.aingcheck.core.wire.models.RankScope
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.JsonObject
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class MeRankSwitchesTest {
    private val newColumns = listOf("token_usage_global", "minigame_global", "duel_rank_group", "duel_rank_global")

    private class Fixture(val h: StoreHarness, val me: MeStore, val switches: RankSwitchesStore)

    private suspend fun TestScope.make(mode: TestServerMode, route: (RecordedRequest) -> Reply?): Fixture {
        val h = StoreHarness(this, route)
        h.serverMode = mode
        h.signIn()
        val switches = RankSwitchesStore(h.context, h.storeScope)
        val links = object : MeLinks {
            override val rankSwitches: RankSwitchesStore get() = switches
        }
        val me = MeStore(
            MeContext(h.session, AppConfig(), meLinks = links), h.storeScope, DrawableCharacterSource.of(listOf("aing")),
            StandardTestDispatcher(testScheduler), { "AAAAAAAA-0000-4000-8000-000000000001" },
        )
        return Fixture(h, me, switches)
    }

    private fun keys(r: RecordedRequest): String =
        (SwiftJson.parse(r.bodyText) as JsonObject).entries.sortedBy { it.key }.joinToString(",") { "${it.key}=${it.value}" }

    /** 서버 쪽 스위치 여섯(처음: 그룹 켬 · 전체 끔 — 계약 §1-8 기본값). 저장마다 바뀌고 응답은 여섯 칸 통째(§13-7). */
    private val server = linkedMapOf(
        "token.group" to true, "token.global" to false, "minigame.group" to true, "minigame.global" to false,
        "duel.group" to true, "duel.global" to false,
    )

    private fun rank(): String = listOf("token", "minigame", "duel").joinToString(",", "{", "}") { k ->
        """"$k":{"group":${server["$k.group"]},"global":${server["$k.global"]}}"""
    }

    private fun route(r: RecordedRequest): Reply? = when {
        r.rpcName == "my_account" -> Reply.Json("""{"status":"ok","rank":${rank()}}""")
        r.rpcName == "set_rank_visibility" -> {
            val b = r.bodyText
            val board = Regex("\"p_board\":\"([a-z]+)\"").find(b)!!.groupValues[1]
            val scope = Regex("\"p_scope\":\"([a-z]+)\"").find(b)!!.groupValues[1]
            server["$board.$scope"] = b.contains("\"p_on\":true")
            Reply.Json("""{"status":"ok","rank":${rank()}}""")
        }
        r.path == "/rest/v1/profiles" && r.method == "GET" ->
            if (r.query.any { it.second.contains("minigame_public") }) Reply.Json("""[{"minigame_public":true}]""")
            else Reply.Json("""[{"token_usage_public":true,"token_usage_collect":true,"focus_mode":false}]""")
        r.path == "/rest/v1/profiles" && r.method == "PATCH" -> Reply.Json("", 204)
        r.rpcName == "my_team_invite_code" -> Reply.Json("""[{"invite_code":"ABCD1234"}]""")
        // 〔판 14 · A45〕 설정을 열면 '로그인한 기기' 메뉴를 세울지 한 번 묻는다(이 시험은 보지 않는다 — 함수 없는 서버로).
        r.rpcName == "my_devices" -> Reply.Json("""{"code":"PGRST202","message":"Could not find the function"}""", 404)
        else -> null
    }

    // 없으면: 전체 · 대결 스위치가 PATCH 로 새 칸을 쓰거나(G01 전 400 · 켜는 날 뒤 RLS 거절), 그룹 쪽이 지금 PATCH 를 잃는다. 여섯 길이 한 곳에서 갈린다.
    @Test
    fun sixSwitchesSaveThroughTheirOwnPaths() = runTest {
        val f = make(TestServerMode.group, ::route)
        f.me.settingsDidAppear()
        advanceUntilIdle()
        assertTrue(f.me.showsRankSwitchPairs)
        assertTrue(f.me.showsGlobalRankSwitches)
        assertTrue(f.me.showsDuelGroupSwitch)
        assertEquals(true, f.me.rankSwitchValue(RankBoardKind.token, RankScope.group), "그룹 쪽은 profiles GET(지금 값 승계)")
        assertEquals(false, f.me.rankSwitchValue(RankBoardKind.token, RankScope.global), "전체는 my_account.rank")
        assertEquals(true, f.me.rankSwitchValue(RankBoardKind.duel, RankScope.group))
        assertEquals(0, f.h.count("my_team_invite_code"), "group 에서는 옛 초대 코드 함수를 부르지 않는다(S7 회수)")

        f.me.setRankSwitch(RankBoardKind.token, RankScope.group, false)
        f.me.setRankSwitch(RankBoardKind.minigame, RankScope.group, false)
        f.me.setRankSwitch(RankBoardKind.token, RankScope.global, true)
        f.me.setRankSwitch(RankBoardKind.minigame, RankScope.global, true)
        f.me.setRankSwitch(RankBoardKind.duel, RankScope.group, false)
        f.me.setRankSwitch(RankBoardKind.duel, RankScope.global, true)
        advanceUntilIdle()

        val patches = f.h.storeRequests.filter { it.method == "PATCH" && it.path == "/rest/v1/profiles" }.map(::keys)
        assertEquals(listOf("token_usage_public=false", "minigame_public=false"), patches, "그룹 쪽 토큰 · 미니게임 = 지금 PATCH 둘")
        val rpcs = f.h.storeRequests.filter { it.rpcName == "set_rank_visibility" }.map(::keys)
        assertEquals(
            listOf(
                "p_board=\"token\",p_on=true,p_scope=\"global\"",
                "p_board=\"minigame\",p_on=true,p_scope=\"global\"",
                "p_board=\"duel\",p_on=false,p_scope=\"group\"",
                "p_board=\"duel\",p_on=true,p_scope=\"global\"",
            ),
            rpcs,
            "전체 둘 · 대결 한 쌍 = set_rank_visibility 넷",
        )
        assertEquals(false, f.me.rankSwitchValue(RankBoardKind.token, RankScope.group))
        assertEquals(true, f.me.rankSwitchValue(RankBoardKind.token, RankScope.global))
        assertEquals(true, f.me.rankSwitchValue(RankBoardKind.minigame, RankScope.global))
        assertEquals(false, f.me.rankSwitchValue(RankBoardKind.duel, RankScope.group))
        assertEquals(true, f.me.rankSwitchValue(RankBoardKind.duel, RankScope.global))
        assertNull(f.me.settingsNotice)
        assertNull(f.switches.notice)
        // ◇ 함정: 새 칸 이름은 어떤 select 문자열 · PATCH 본문에도 없다.
        for (r in f.h.storeRequests.filter { it.path == "/rest/v1/profiles" }) {
            val text = r.bodyText + r.query.joinToString("&") { "${it.first}=${it.second}" }
            for (column in newColumns) assertFalse(text.contains(column), "profiles 요청에 새 칸 $column")
        }
        // 같은 값으로 다시 누르면 아무것도 안 보낸다.
        val before = f.h.storeRequests.size
        f.me.setRankSwitch(RankBoardKind.duel, RankScope.global, true)
        advanceUntilIdle()
        assertEquals(before, f.h.storeRequests.size)
        f.h.assertClean()
    }

    // 없으면: 저장 실패가 켜진 채로 남아 서버와 화면이 갈린다(낙관 반영 → 되돌림 + 한 줄).
    @Test
    fun failedGlobalSaveRevertsAndSaysSo() = runTest {
        val f = make(TestServerMode.group) { r -> if (r.rpcName == "set_rank_visibility") Reply.serverDown else route(r) }
        f.me.settingsDidAppear()
        advanceUntilIdle()
        f.me.setRankSwitch(RankBoardKind.token, RankScope.global, true)
        assertEquals(true, f.me.rankSwitchValue(RankBoardKind.token, RankScope.global), "낙관 반영")
        advanceUntilIdle()
        assertEquals(false, f.me.rankSwitchValue(RankBoardKind.token, RankScope.global), "실패면 되돌림")
        assertEquals(com.yehsung.aingcheck.core.stores.rankings.RankingsText.switchSaveFailed, f.switches.notice)
        f.h.assertClean()
    }

    // 없으면: legacy(켜는 날 전) 설정 화면에 전체 · 대결 스위치가 서거나 my_account 를 불러 판 9 와 다른 호출이 나간다.
    @Test
    fun legacyKeepsVersion9TwoSwitches() = runTest {
        val f = make(TestServerMode.legacy, ::route)
        f.me.settingsDidAppear()
        advanceUntilIdle()
        assertFalse(f.me.showsRankSwitchPairs)
        assertFalse(f.me.showsGlobalRankSwitches)
        assertFalse(f.me.showsDuelGroupSwitch)
        assertEquals(0, f.h.count("my_account"))
        assertEquals(1, f.h.count("my_team_invite_code"), "legacy 는 판 9 그대로 초대 코드를 읽는다")
        assertEquals("ABCD1234", f.me.inviteCode)
        f.me.setTokenUsagePublic(false)
        advanceUntilIdle()
        assertEquals(listOf("token_usage_public=false"), f.h.storeRequests.filter { it.method == "PATCH" }.map(::keys))
        assertEquals(0, f.h.count("set_rank_visibility"))
        f.h.assertClean()
    }
}
