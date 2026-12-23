// 〔판 15 · 게임 끄고 켜기 — 계약 .claude/game-switch-1212/devices/TODO-android.md §1〕 1:1 언덕 수락이 game_off 면 그 카드를 감추고 스위치를 곧바로 다시 읽는다.
package com.yehsung.aingcheck.core.stores.hillduel

import com.yehsung.aingcheck.core.stores.games.GameBlockHook
import com.yehsung.aingcheck.core.stores.gomoku.StubReply
import com.yehsung.aingcheck.core.stores.gomoku.settle
import com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchText
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class HillDuelGameSwitchTest {
    private class Hook : GameBlockHook {
        var switchedOff = 0
        override fun reason(key: String): String? = null
        override fun serverRefused() {}
        override fun switchedOff() { switchedOff += 1 }
    }

    // 없으면: 쉬는 중인 언덕 신청 카드가 남아 [수락]을 누를 때마다 같은 거절을 받는다(탭 배지 · 알림도 그 카드를 센다).
    @Test
    fun acceptRefusedAsGameOffHidesThatInviteAndRereadsSwitches() = runTest {
        val r = hdRig()
        r.server.respondWith("hill_duel_android_min_build") { _, _ -> StubReply.Json("1") }
        r.server.respondWith("hill_duel_lobby") { _, _ -> StubReply.Json(hdLobby(incoming = 1)) }
        r.store.refreshDoor(force = true)
        r.store.loadLobby(users = true)
        settle()
        val hook = Hook()
        r.store.gameBlockHook = hook
        val invite = r.store.visibleInvites.single().matchId!!
        r.server.respondWith("hill_duel_respond") { _, _ -> StubReply.Json("""{"status":"game_off"}""") }
        r.store.respond(invite, accept = true)
        settle()
        assertEquals(GameSwitchText.off, r.store.notice, "맥 · 아이폰과 같은 한 줄")
        assertTrue(r.store.visibleInvites.none { it.matchId == invite }, "거절된 카드는 감춘다")
        assertEquals(1, hook.switchedOff, "스위치를 곧바로 다시 읽는다")
    }
}
