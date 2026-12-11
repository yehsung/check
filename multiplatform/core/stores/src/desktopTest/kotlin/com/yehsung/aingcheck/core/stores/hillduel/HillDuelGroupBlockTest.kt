// 계약: .claude/group-game-limit-1207/CONTRACT-GGL.md §4-1 · §4-2 · §6-1 · 대표 #d_kYCWMB54nmSW(언덕을 게임 잠그기와 같은 판에)
// 〔판 14 · 언덕 합침〕 1:1 언덕 드라이브도 그룹 게임 잠그기의 같은 문을 지난다:
// 로비 사람 줄 `game_blocked`(맨 뒤 · '이 게임 못 함' · 신청 막음) · 서버 거절(그룹 이름을 붙이고 다시 읽기 · 옛 이름 target_game_blocked 도 같은 글) ·
// 〔GGL v2〕 받은 신청은 서버가 수락을 거절한 카드만 까닭 + [거절]만(내 그룹 막힘만으로는 잠그지 않는다). 고리가 없거나 스위치가 꺼졌으면 판 13 그대로.
package com.yehsung.aingcheck.core.stores.hillduel

import com.yehsung.aingcheck.core.rules.groupgames.GameBlockText
import com.yehsung.aingcheck.core.stores.games.GameBlockHook
import com.yehsung.aingcheck.core.stores.gomoku.StubReply
import com.yehsung.aingcheck.core.stores.gomoku.settle
import com.yehsung.aingcheck.core.wire.games.HillDuelActionResponse
import com.yehsung.aingcheck.core.wire.games.HillDuelRPCStatus
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

private const val A = "00000000-0000-4000-8000-00000000000a"
private const val B = "00000000-0000-4000-8000-00000000000b"
private const val C = "00000000-0000-4000-8000-00000000000c"
private const val INVITE = "eeeeeeee-0000-4000-8000-000000000000"
private const val REASON = "구름 그룹 사람끼리는 할 수 없는 게임이에요"

@OptIn(ExperimentalCoroutinesApi::class)
class HillDuelGroupBlockTest {
    private class Hook(var reason: String?) : GameBlockHook {
        var refused = 0
        val asked = mutableListOf<String>()
        override fun reason(key: String): String? { asked += key; return reason }
        override fun serverRefused() { refused += 1 }
    }

    /** 문이 열린 언덕 1:1(받은 신청 하나 · 사람 셋 — 서버 차례로 막힌 A 가 맨 앞). */
    private suspend fun TestScope.open(lobby: String = hdLobby(incoming = 1)): HdRig {
        val r = hdRig()
        r.server.respondWith("hill_duel_android_min_build") { _, _ -> StubReply.Json("1") }
        r.server.respondWith("hill_duel_lobby") { _, _ -> StubReply.Json(lobby) }
        r.store.refreshDoor(force = true)
        r.store.loadLobby(users = true)
        settle()
        assertTrue(r.store.doorOpen)
        return r
    }

    private val threeUsers = hdLobby(incoming = 1).replace(
        Regex(""""users": \[.*]}""", RegexOption.DOT_MATCHES_ALL),
        """"users": [
            {"id":"$A","display_name":"막힌 사람","capable":true,"in_match":false,"game_blocked":true},
            {"id":"$B","display_name":"보통 사람","capable":true,"in_match":false,"game_blocked":false},
            {"id":"$C","display_name":"옛 서버 사람","capable":true,"in_match":false}]}""",
    )

    // 없으면: 언덕 로비에서 그룹이 막은 사람에게 [신청]이 켜져 서버 거절만 받거나, 막힌 사람이 맨 앞에 서서 고를 사람을 가린다.
    @Test
    fun lobbyPutsBlockedPeopleLastAndUnchallengeable() = runTest {
        val r = open(threeUsers)
        assertEquals(listOf(B, C, A), r.store.visibleUsers.map { it.id }, "막힌 사람은 빼지 않고 맨 뒤 · 나머지는 서버 차례")
        val blocked = r.store.visibleUsers.last()
        assertEquals(true, blocked.gameBlocked)
        assertFalse(blocked.canBeChallenged)
        assertEquals(GameBlockText.lobbyUserBlocked, HillDuelPhoneText.userStatus(blocked))
        assertTrue(r.store.visibleUsers.first().canBeChallenged)
        assertTrue(r.store.visibleUsers[1].canBeChallenged, "칸이 없으면(꺼짐 · 옛 서버) 막지 않는다")
        assertEquals(HillDuelPhoneText.canChallenge, HillDuelPhoneText.userStatus(r.store.visibleUsers[1]))
    }

    // 없으면: 서버가 '내 그룹이 막음'으로 거절해도 이름 없는 한 줄(또는 빈 줄 — 옛 unknown)만 남고 막힘을 다시 읽지 않아 다른 입구가 열린 채다.
    @Test
    fun challengeRefusalNamesMyGroupAndRefetchesBlocks() = runTest {
        val r = open()
        val hook = Hook(REASON)
        r.store.gameBlockHook = hook
        r.server.respondWith("hill_duel_challenge") { _, _ -> StubReply.Json("""{"status":"game_blocked"}""") }
        r.store.challenge(HD_PEER)
        settle()
        assertEquals(REASON, r.store.notice)
        assertEquals(1, hook.refused)
        assertEquals(listOf("hill"), hook.asked.distinct(), "언덕 1:1 은 혼자 판과 한 키(hill)")

        r.server.respondWith("hill_duel_challenge") { _, _ -> StubReply.Json("""{"status":"target_game_blocked"}""") }
        r.store.challenge(HD_PEER)
        settle()
        assertEquals(REASON, r.store.notice, "v2 — 옛 이름 target_game_blocked 도 같은 글(그룹 이름)")
    }

    // 고리가 없는 조립(Windows · 판 13 조립)도 거절 글은 나온다 — 이름 없는 한 줄. 선은 두 이름을 unknown 으로 접지 않는다.
    @Test
    fun withoutAHookTheRefusalStaysNameless() = runTest {
        val r = open()
        r.server.respondWith("hill_duel_challenge") { _, _ -> StubReply.Json("""{"status":"game_blocked"}""") }
        r.store.challenge(HD_PEER)
        settle()
        assertEquals(GameBlockText.blockedFallback, r.store.notice)
        assertEquals(HillDuelRPCStatus.gameBlocked, SwiftJson.decode(HillDuelActionResponse.serializer(), """{"status":"game_blocked"}""").status)
        assertEquals(HillDuelRPCStatus.targetGameBlocked, SwiftJson.decode(HillDuelActionResponse.serializer(), """{"status":"target_game_blocked"}""").status)
    }

    // 없으면: 앱이 아직 막힘을 모를 때 수락하다 거절되면 카드에 [수락]이 그대로 남아 같은 거절을 거듭 받는다(§4-2 수락 = 나 game_blocked).
    @Test
    fun acceptRefusedByTheServerLeavesOnlyDeclineOnThatCard() = runTest {
        val r = open()
        val hook = Hook(null) // 아직 막힘을 모른다(team_mine 을 다시 읽기 전)
        r.store.gameBlockHook = hook
        assertNull(r.store.inviteBlockReason(INVITE), "기준선: 막힘을 모르면 카드는 그대로")
        r.server.respondWith("hill_duel_respond") { _, _ -> StubReply.Json("""{"status":"game_blocked"}""") }
        r.store.respond(INVITE, accept = true)
        settle()
        assertEquals(1, r.server.count("hill_duel_respond"))
        assertEquals(GameBlockText.blockedFallback, r.store.notice, "이름을 모르면 이름 없는 한 줄")
        assertEquals(1, hook.refused, "거절 뒤 곧바로 막힘을 다시 읽는다")
        assertEquals(GameBlockText.blockedFallback, r.store.inviteBlockReason(INVITE), "거절된 신청 카드는 까닭 + [거절]만")
        assertNull(r.store.inviteBlockReason("eeeeeeee-0000-4000-8000-0000000000ff"), "다른 신청은 그대로")
        hook.reason = REASON // 다시 읽은 뒤엔 이름 붙은 글
        assertEquals(REASON, r.store.inviteBlockReason(INVITE))
        // 상대가 못 함(신청자가 막힘)은 내 카드를 잠그지 않는다.
        hook.reason = null
        r.server.respondWith("hill_duel_respond") { _, _ -> StubReply.Json("""{"status":"target_game_blocked"}""") }
        r.store.respond("eeeeeeee-0000-4000-8000-0000000000ff", accept = true)
        settle()
        assertEquals(GameBlockText.targetBlocked, r.store.notice)
        assertNull(r.store.inviteBlockReason("eeeeeeee-0000-4000-8000-0000000000ff"))
        r.store.reset()
        assertNull(r.store.inviteBlockReason(INVITE), "로그아웃 · 리셋은 거절 기억을 걷는다")
    }

    // 없으면: 막힘을 아는데도 수락을 보내 서버 거절만 받는다 — [거절]은 막힘과 상관없이 늘 간다.
    @Test
    fun aKnownGroupBlockStillSendsTheAcceptAndOnlyTheRefusalLocksTheCard() = runTest {
        // 〔GGL v2〕 없으면(v1 이 남으면): 내 그룹이 언덕을 막았다는 것만으로 수락을 보내지 않아 다른 그룹 사람의 신청도 못 받는다.
        val r = open()
        r.store.gameBlockHook = Hook(REASON)
        assertNull(r.store.inviteBlockReason(INVITE), "서버가 거절하기 전에는 [수락]")
        r.server.respondWith("hill_duel_respond") { _, _ -> StubReply.Json("""{"status":"game_blocked"}""") }
        r.store.respond(INVITE, accept = true)
        settle()
        assertEquals(1, r.server.count("hill_duel_respond"), "수락을 보내지 않았다")
        assertEquals(REASON, r.store.notice)
        assertEquals(REASON, r.store.inviteBlockReason(INVITE), "서버 거절 뒤 그 카드는 까닭 + [거절]만")
        r.server.respondWith("hill_duel_respond") { _, _ -> StubReply.Json("""{"status":"ok"}""") }
        r.store.respond(INVITE, accept = false)
        settle()
        assertEquals(2, r.server.count("hill_duel_respond"), "거절은 보낸다")
    }

    // 스위치 꺼짐(= 막힘 값 없음 · 칸 없음)이면 판 13 과 똑같다: 수락은 서버로 가고, 카드는 그대로, 로비 차례는 서버 그대로.
    @Test
    fun switchOffBehavesExactlyAsBefore() = runTest {
        val r = open()
        val hook = Hook(null)
        r.store.gameBlockHook = hook
        assertNull(r.store.inviteBlockReason(INVITE))
        assertEquals(listOf(HD_PEER), r.store.visibleUsers.map { it.id })
        assertNull(r.store.visibleUsers.single().gameBlocked)
        r.server.respondWith("hill_duel_respond") { _, _ -> StubReply.Json("""{"status":"busy"}""") }
        r.store.respond(INVITE, accept = true)
        settle()
        assertEquals(1, r.server.count("hill_duel_respond"))
        assertEquals("지금 다른 대결 중이에요", r.store.notice, "다른 거절 글은 그대로")
        assertEquals(0, hook.refused, "막힘 아닌 거절은 다시 읽지 않는다")
        assertNull(r.store.inviteBlockReason(INVITE))
    }
}
