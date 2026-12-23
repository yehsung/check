// 〔판 15 · 게임 끄고 켜기 — 계약 .claude/game-switch-1212/devices/TODO-android.md §4〕 쉬는 중인 게임의 신청 알림:
// 앞이면 띄우지 않는다(앱 안 배너도 없음) · 뒤면 [수락] 없이 게시한다(눌러 열면 routeStep 이 게임 탭 + 안내 한 줄). 켜진 게임은 지금과 같다.
package com.yehsung.aingcheck.android.push

import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchKeys
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class NotificationSpecGameSwitchTest {
    private val match = "aaaa0000-0000-4000-8000-000000000001"
    private val gomoku = mapOf("type" to "gomoku_invite", "match_id" to match, "title" to "오목 신청", "body" to "한 판 할래요?")
    private val tetris = mapOf("type" to "tetris_invite", "match_id" to match, "from_user_id" to "bbbb0000-0000-4000-8000-000000000002")

    // 없으면: 꺼진 오목 신청이 뒤에서 [수락] 단추를 달고 와 눌러도 서버가 game_off 로 거절한다(눌러 열기는 routeStep 이 막지만 단추는 헛돈다).
    @Test
    fun offGomokuInviteInTheBackgroundPostsWithoutAccept() {
        val on = NotificationSpecs.decide(gomoku, viewing = null, duelsEnabled = true, isForeground = false)
        assertEquals("켜진 오목은 [수락]이 있다(기준선)", 1, (on as PushDecision.Post).spec.actions.size)
        val off = NotificationSpecs.decide(gomoku, viewing = null, duelsEnabled = true, isForeground = false, switchedOff = setOf(GameSwitchKeys.gomoku))
        off as PushDecision.Post
        assertTrue("꺼진 오목은 [수락] 없음", off.spec.actions.isEmpty())
        assertEquals("눌러 열기는 그대로(routeStep 이 막는다)", AingRoute.GomokuInvite(match), off.spec.tap.route)
    }

    // 없으면: 앱을 보고 있는데 쉬는 중인 게임 신청이 시스템 알림으로 뜬다(아이폰 willPresent .hidden 과 어긋남).
    @Test
    fun offInviteInTheForegroundIsHiddenWithoutBanner() {
        val off = NotificationSpecs.decide(tetris, viewing = AingRoute.Now, isForeground = true, switchedOff = setOf(GameSwitchKeys.tetrisDuel))
        off as PushDecision.Hide
        assertEquals(null, off.preview)
        assertEquals(null, off.fallback)
        assertTrue("켜진 테트리스는 앞에서도 게시(기준선)", NotificationSpecs.decide(tetris, viewing = AingRoute.Now, isForeground = true) is PushDecision.Post)
    }

    // 없으면: 혼자 테트리스를 끈 것이 1:1 신청을 숨긴다(blockKey 와 스위치 키가 갈린다 — 계약 §2).
    @Test
    fun soloTetrisSwitchDoesNotHideTheDuelInvite() {
        val d = NotificationSpecs.decide(tetris, viewing = AingRoute.Now, isForeground = true, switchedOff = setOf(GameSwitchKeys.tetris))
        assertTrue(d is PushDecision.Post)
    }

    @Test
    fun everyInviteChannelHasASwitchKey() {
        val invites = AingChannel.entries.filter { it.id.endsWith("_invite") }
        for (c in invites) assertTrue("${c.id} 에 스위치 키가 없다", NotificationSpecs.switchKey(c) in GameSwitchKeys.all)
        assertEquals(null, NotificationSpecs.switchKey(AingChannel.MESSAGE))
    }
}
