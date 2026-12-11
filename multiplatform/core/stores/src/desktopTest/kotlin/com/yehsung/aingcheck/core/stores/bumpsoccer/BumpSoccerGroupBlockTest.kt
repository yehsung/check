// 계약: .claude/group-game-limit-1207/CONTRACT-GGL.md §4-1 · §4-2 · §6-1 · 대표 #d_ln8ChyZNC6hy(축구 · 탱크를 언덕처럼 세 판에)
// 〔판 14 · 축구 합침〕 1:1 박치기 축구도 그룹 게임 잠그기의 같은 문을 지난다(언덕 HillDuelGroupBlockTest 와 같은 꼴):
// 로비 사람 줄 `game_blocked`(맨 뒤 · '이 게임 못 함' · 신청 막음) · 서버 거절(그룹 이름을 붙이고 다시 읽기 · 옛 이름 target_game_blocked 도 같은 글) ·
// 〔GGL v2〕 받은 신청은 서버가 수락을 거절한 카드만 까닭 + [거절]만(내 그룹 막힘만으로는 잠그지 않는다). 고리가 없거나 스위치가 꺼졌으면 판 13 그대로.
package com.yehsung.aingcheck.core.stores.bumpsoccer

import com.yehsung.aingcheck.core.rules.groupgames.GameBlockText
import com.yehsung.aingcheck.core.stores.games.GameBlockHook
import com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelStatus
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

private const val REASON = "구름 그룹 사람끼리는 할 수 없는 게임이에요"
private const val X = "00000000-0000-4000-8000-0000000000cc"

@OptIn(ExperimentalCoroutinesApi::class)
class BumpSoccerGroupBlockTest {
    private class Hook(var reason: String?) : GameBlockHook {
        var refused = 0
        val asked = mutableListOf<String>()
        override fun reason(key: String): String? { asked += key; return reason }
        override fun serverRefused() { refused += 1 }
    }

    private class P(val rig: BsdRig, val a: BumpSoccerDuelStore, val b: BumpSoccerDuelStore) { val server get() = rig.server }

    private fun TestScope.pair(): P {
        val clock = BsdClock()
        val rig = BsdRig(this, clock, BsdServer(clock), com.yehsung.aingcheck.core.stores.lockstep.MemoryLockstepHub())
        return P(rig, rig.store(BSD_A), rig.store(BSD_B))
    }

    /** B 에게 A 의 신청 하나가 와 있는 로비(문 열림). 반환 = 받은 신청 id. */
    private suspend fun TestScope.incoming(p: P): String {
        p.a.refreshDoor(force = true)
        p.b.refreshDoor(force = true)
        p.a.loadLobby(users = true)
        p.a.challenge(BSD_B)
        p.b.loadLobby(users = true)
        bsdSettle()
        return p.b.visibleInvites.firstOrNull()?.matchId ?: error("받은 신청이 안 섰다")
    }

    private fun user(id: String, name: String, blocked: Boolean?): Map<String, Any?> =
        mapOf("id" to id, "display_name" to name, "character" to "fox", "capable" to true, "is_working" to false, "in_match" to false) +
            (if (blocked == null) emptyMap() else mapOf("game_blocked" to blocked))

    // 없으면: 축구 로비에서 그룹이 막은 사람에게 [신청]이 켜져 서버 거절만 받거나, 막힌 사람이 맨 앞에 서서 고를 사람을 가린다.
    @Test
    fun lobbyPutsBlockedPeopleLastAndUnchallengeable() = runTest {
        val p = pair()
        p.server.usersFor = { listOf(user(X, "막힌 사람", true), user(BSD_B, "보통 사람", false), user("00000000-0000-4000-8000-0000000000dd", "옛 서버 사람", null)) }
        p.a.refreshDoor(force = true)
        p.a.loadLobby(users = true)
        bsdSettle()
        val ids = p.a.visibleUsers.map { it.id }
        assertEquals(listOf(BSD_B, "00000000-0000-4000-8000-0000000000dd", X), ids, "막힌 사람은 빼지 않고 맨 뒤 · 나머지는 서버 차례")
        val blocked = p.a.visibleUsers.last()
        assertFalse(blocked.canBeChallenged)
        assertTrue(BumpSoccerDuelPhoneText.userStatus(blocked).startsWith(GameBlockText.lobbyUserBlocked), BumpSoccerDuelPhoneText.userStatus(blocked))
        assertTrue(p.a.visibleUsers[0].canBeChallenged)
        assertTrue(p.a.visibleUsers[1].canBeChallenged, "칸이 없으면(꺼짐 · 옛 서버) 막지 않는다")
    }

    // 없으면: 서버가 '내 그룹이 막음'으로 거절해도 이름 없는 한 줄만 남고 막힘을 다시 읽지 않아 다른 입구가 열린 채다.
    @Test
    fun challengeRefusalNamesMyGroupAndRefetchesBlocks() = runTest {
        val p = pair()
        p.a.refreshDoor(force = true)
        p.a.loadLobby(users = true)
        val hook = Hook(REASON)
        p.a.gameBlockHook = hook
        p.server.challengeRefusal = "game_blocked"
        p.a.challenge(BSD_B)
        bsdSettle()
        assertEquals(REASON, p.a.notice)
        assertEquals(1, hook.refused)
        assertEquals(listOf("bump_soccer"), hook.asked.distinct(), "축구 1:1 은 혼자 연습 · 대기방과 한 키(bump_soccer)")

        p.server.challengeRefusal = "target_game_blocked"
        p.a.challenge(BSD_B)
        bsdSettle()
        assertEquals(REASON, p.a.notice, "v2 — 옛 이름 target_game_blocked 도 같은 글(그룹 이름)")
    }

    // 없으면: 앱이 아직 막힘을 모를 때 수락하다 거절되면 카드에 [수락]이 그대로 남아 같은 거절을 거듭 받는다(§4-2 수락 = 나 game_blocked).
    @Test
    fun acceptRefusedByTheServerLeavesOnlyDeclineOnThatCard() = runTest {
        val p = pair()
        val invite = incoming(p)
        val hook = Hook(null)
        p.b.gameBlockHook = hook
        assertNull(p.b.inviteBlockReason(invite), "기준선: 막힘을 모르면 카드는 그대로")
        p.server.respondRefusal = "game_blocked"
        p.b.respond(invite, accept = true)
        bsdSettle()
        assertEquals(GameBlockText.blockedFallback, p.b.notice, "이름을 모르면 이름 없는 한 줄")
        assertEquals(1, hook.refused, "거절 뒤 곧바로 막힘을 다시 읽는다")
        assertEquals(GameBlockText.blockedFallback, p.b.inviteBlockReason(invite), "거절된 신청 카드는 까닭 + [거절]만")
        assertNull(p.b.inviteBlockReason("eeeeeeee-0000-4000-8000-0000000000ff"), "다른 신청은 그대로")
        hook.reason = REASON
        assertEquals(REASON, p.b.inviteBlockReason(invite), "다시 읽은 뒤엔 이름 붙은 글")
        hook.reason = null
        p.server.respondRefusal = "target_game_blocked"
        p.b.respond("eeeeeeee-0000-4000-8000-0000000000ff", accept = true)
        bsdSettle()
        assertNull(p.b.inviteBlockReason("eeeeeeee-0000-4000-8000-0000000000ff"), "상대가 못 함은 내 카드를 잠그지 않는다")
        p.b.reset()
        assertNull(p.b.inviteBlockReason(invite), "로그아웃 · 리셋은 거절 기억을 걷는다")
    }

    // 〔GGL v2〕 없으면(v1 이 남으면): 내 그룹이 축구를 막았다는 것만으로 수락을 보내지 않아 다른 그룹 사람의 신청도 못 받는다.
    //   서버가 거절한 뒤에만 그 카드가 까닭 + [거절]만 — [거절]은 늘 간다.
    @Test
    fun aKnownGroupBlockStillSendsTheAcceptAndOnlyTheRefusalLocksTheCard() = runTest {
        val p = pair()
        val invite = incoming(p)
        p.b.gameBlockHook = Hook(REASON)
        assertNull(p.b.inviteBlockReason(invite), "서버가 거절하기 전에는 [수락]")
        val before = p.server.log.count { it.rpc == "bump_soccer_respond" }
        p.server.respondRefusal = "game_blocked"
        p.b.respond(invite, accept = true)
        bsdSettle()
        assertEquals(before + 1, p.server.log.count { it.rpc == "bump_soccer_respond" }, "수락을 보내지 않았다")
        assertEquals(REASON, p.b.notice)
        assertEquals(REASON, p.b.inviteBlockReason(invite))
        p.server.respondRefusal = null
        p.b.respond(invite, accept = false)
        bsdSettle()
        assertEquals(before + 2, p.server.log.count { it.rpc == "bump_soccer_respond" }, "[거절]이 안 나갔다")
    }

    // 스위치 꺼짐(고리가 null 을 주거나 없음) = 판 13 그대로: 수락이 나가고 카드 · 로비 차례가 그대로다.
    @Test
    fun switchOffIsTheSameAsBefore() = runTest {
        val p = pair()
        val invite = incoming(p)
        p.b.gameBlockHook = Hook(null)
        assertNull(p.b.inviteBlockReason(invite))
        p.b.respond(invite, accept = true)
        bsdSettle()
        assertTrue(p.server.log.any { it.rpc == "bump_soccer_respond" && it.status == "ok" }, "꺼짐인데 수락이 안 나갔다")
        assertEquals(BumpSoccerDuelStatus.gameBlocked, BumpSoccerDuelStatus.of("game_blocked"))
        assertEquals(BumpSoccerDuelStatus.targetGameBlocked, BumpSoccerDuelStatus.of("target_game_blocked"))
    }
}
