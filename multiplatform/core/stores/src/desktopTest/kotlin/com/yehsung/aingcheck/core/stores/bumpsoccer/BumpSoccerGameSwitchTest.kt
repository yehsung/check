// 〔판 15 · 게임 끄고 켜기 — 계약 .claude/game-switch-1212/devices/TODO-android.md §1〕 박치기 축구 1:1 수락이 game_off 면 그 카드를 감추고 스위치를 곧바로 다시 읽는다.
package com.yehsung.aingcheck.core.stores.bumpsoccer

import com.yehsung.aingcheck.core.stores.games.GameBlockHook
import com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchText
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
class BumpSoccerGameSwitchTest {
    private class Hook : GameBlockHook {
        var switchedOff = 0
        override fun reason(key: String): String? = null
        override fun serverRefused() {}
        override fun switchedOff() { switchedOff += 1 }
    }

    // 없으면: 쉬는 중인 축구 신청 카드가 남아 [수락]을 누를 때마다 같은 거절을 받는다.
    @Test
    fun acceptRefusedAsGameOffHidesThatInviteAndRereadsSwitches() = runTest {
        val clock = BsdClock()
        val rig = BsdRig(this, clock, BsdServer(clock), com.yehsung.aingcheck.core.stores.lockstep.MemoryLockstepHub())
        val a = rig.store(BSD_A)
        val b = rig.store(BSD_B)
        a.refreshDoor(force = true)
        b.refreshDoor(force = true)
        a.loadLobby(users = true)
        a.challenge(BSD_B)
        b.loadLobby(users = true)
        bsdSettle()
        val invite = b.visibleInvites.first().matchId
        val hook = Hook()
        b.gameBlockHook = hook
        rig.server.respondRefusal = "game_off"
        b.respond(invite, accept = true)
        bsdSettle()
        assertEquals(GameSwitchText.off, b.notice, "맥 · 아이폰과 같은 한 줄")
        assertTrue(b.visibleInvites.none { it.matchId == invite }, "거절된 카드는 감춘다")
        assertEquals(1, hook.switchedOff, "스위치를 곧바로 다시 읽는다")
    }
}
