// 계약: .claude/group-game-limit-1207/CONTRACT-GGL.md §4-1 · §5 · 인계 §4 '컴퓨터 상대'
// 〔판 14 · 그룹 게임 잠그기〕 게임 스토어가 조립의 막힘 문(GameBlockHook)을 읽는 두 자리 — 컴퓨터 상대 가드 · 서버 거절 한 줄(그룹 이름 + 다시 읽기).
// 오목 하나로 잰다: 다른 일곱(체스 · 뒤집기 · 마작 연습 · 알까기 연습 · 테트리스 · 길건너 · 큐브)도 같은 문(setNotice · localBlock)을 지난다.
package com.yehsung.aingcheck.core.stores.gomoku

import com.yehsung.aingcheck.core.rules.groupgames.GameBlockText
import com.yehsung.aingcheck.core.rules.renju.GomokuColor
import com.yehsung.aingcheck.core.stores.games.GameBlockHook
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class GomokuGroupBlockTest {
    private val named = "막기 시험 하나 그룹이 막아 둔 게임이에요"

    private class Hook(var blocked: Set<String>, val named: String) : GameBlockHook {
        var refusals = 0
        override fun reason(key: String): String? = if (key in blocked) named else null
        override fun serverRefused() { refusals += 1 }
    }

    private fun TestScope.rig(configure: DuelStubServer.() -> Unit = {}): Pair<GomokuStore, DuelStubServer> {
        val server = DuelStubServer(this).apply(configure)
        val host = FakeDuelHost(server.service { contractClock }, gomokuUser("C"), clockNow = { contractClock })
        val store = GomokuStore(storeScope(), host)
        store.clock = { contractClock }
        return store to server
    }

    // 없으면: 그룹이 오목을 막았는데 컴퓨터 상대 판이 열린다(서버를 안 거치는 판 — 앱 말고 막을 데가 없다).
    @Test
    fun computerOpponentIsRefusedWithTheReason() = runTest {
        val (store, _) = rig()
        val hook = Hook(setOf("gomoku"), named)
        store.gameBlockHook = hook
        store.aiMoveChooser = { _, _ -> null }
        store.startAIMatch(GomokuColor.black)
        assertFalse(store.isAIMatch, "막혔는데 컴퓨터 판이 열렸다")
        assertEquals(named, store.notice)
        assertEquals(0, hook.refusals, "앱이 미리 막은 것은 서버 거절이 아니다")

        hook.blocked = emptySet()
        store.setNotice(null)
        store.startAIMatch(GomokuColor.black)
        assertTrue(store.isAIMatch, "풀리면 다시 열린다")
    }

    // 없으면: 서버가 game_blocked 로 거절해도 이름 없는 한 줄만 남고 자물쇠가 다음 게임 탭 열기까지 안 선다(§5 — 곧바로 다시 읽기).
    @Test
    fun serverRefusalNamesTheGroupAndAsksForFreshBlocks() = runTest {
        val (store, server) = rig { queue("gomoku_challenge", StubReply.Json("""{"status":"game_blocked"}"""), StubReply.Json("""{"status":"target_game_blocked"}""")) }
        val hook = Hook(setOf("gomoku"), named)
        store.gameBlockHook = hook
        store.challenge(gomokuUser("B"))
        settle()
        assertEquals(named, store.notice)
        assertEquals(1, hook.refusals)
        store.challenge(gomokuUser("B"))
        settle()
        assertEquals(GameBlockText.targetBlocked, store.notice, "상대 막힘 = 이름 · 까닭 없는 글")
        assertEquals(1, hook.refusals, "상대 막힘은 내 막힘을 다시 읽지 않는다")
        assertEquals(2, server.count("gomoku_challenge"))
    }

    // 없으면: 문이 없는 조립(Windows · 판 13 시험)에서 거절이 '잠시 후 다시'로 접힌다 — 다시 해도 안 되는 일이다.
    @Test
    fun withoutTheHookTheUnnamedLineStays() = runTest {
        val (store, _) = rig { queue("gomoku_challenge", StubReply.Json("""{"status":"game_blocked"}""")) }
        store.challenge(gomokuUser("B"))
        settle()
        assertEquals(GameBlockText.blockedFallback, store.notice)
    }

    // 〔판 14 · §6-1〕 없으면: 로비에서 그 게임을 못 하는 사람에게 [도전]이 켜져 누르면 그제서야 거절이 뜬다.
    @Test
    fun lobbyChallengeGateSkipsPeopleWhoCannotPlayGomoku() = runTest {
        val (store, _) = rig()
        val open = GomokuUser("d-1", "가나", null, null, isWorking = true, isCapable = true, inMatch = false)
        assertTrue(GomokuPhoneChallengeGate.isEnabled(open, store), "기준선: 막힘 없는 사람은 신청할 수 있다")
        assertFalse(GomokuPhoneChallengeGate.isEnabled(open.copy(isGameBlocked = true), store))
    }
}
