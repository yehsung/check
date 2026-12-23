@file:OptIn(ExperimentalTestApi::class)
// 원본 없음 — 12-22 입력 연결 검토(아이폰 1번 '판 끝 남은 쥔 값')를 안드로이드에서 손가락으로 잰다(#d_QTeHg0KMNYRG 고침 뒤 · 두 폰 짝 맞추기).
//
// 아이폰 고장: 막대를 쥔 채 판이 끝나면 조작 띠가 결과 줄로 바뀌며 '놓음'이 안 와 쥔 값이 남았고, [다시 하기]로 연 다음 판 3-2-1 부터
// 손을 안 대도 탱크가 그 쪽으로 갔다(상대 화면에도). 안드로이드는 같은 자리에서 TankStick 의 손짓이 거둬지며(조작 띠가 화면에서 빠짐)
// finally 의 onEnd → `TankDuelFacts.setMoves(0)` 이 온다 — 이 시험이 그 길을 **손가락으로** 지킨다:
//  막대를 쥔 채(떼지 않고) 한 판이 끝까지 간다 → 결과 카드 · 조작 띠가 빠진 뒤 화면 쥔 값 0 · 코어 걸쇠 빔 → 손가락을 뗀다(갈 곳 없음) →
//  [다시 하기] 손가락 → 다시 신청이 서버로 간다 → 상대가 받아 새 판 → 3-2-1 · 판 60장 동안 손을 안 댄다 → 내 탱크는 제자리(내 예측 · 내 확정 ·
//  상대 기기 확정 모두) · 걸쇠 빔.
package com.yehsung.aingcheck.ui.games.tankduel

import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.click
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.runDesktopComposeUiTest
import com.yehsung.aingcheck.core.rules.lockstep.TankDuelSeat
import com.yehsung.aingcheck.core.rules.minigame.tank.TankInput
import com.yehsung.aingcheck.core.rules.minigame.tank.TankMath
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelPhase
import com.yehsung.aingcheck.core.stores.tankduel.aim
import com.yehsung.aingcheck.core.stores.tankduel.pressFire
import com.yehsung.aingcheck.core.stores.tankduel.screen
import com.yehsung.aingcheck.core.stores.tankduel.setMove
import com.yehsung.aingcheck.core.stores.tankduel.takesKeys
import com.yehsung.aingcheck.core.wire.games.TankDuelWire
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertTrue
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelScreen as DuelStage

class TankDuelRematchTouchDesktopTest {
    private companion object {
        const val W = 390
        const val H = 844
        const val NEXT_MATCH = "7a7c0000-0000-4000-8000-000000001223"
    }

    /** 상대(맥 흉내 — 키보드 길): 나를 겨누고 60장마다 축을 바꿔 움직이며 50장마다 쏜다(④와 같은 봇). */
    private fun playingPeer(d: TouchDuel): (Int) -> Unit = bot@{ step ->
        val p = d.peer
        if (!p.takesKeys) return@bot
        val s = p.session ?: return@bot
        val seat = TankDuelSeat(1 - d.meSide)
        val e = s.engine.engine
        val me = e.tanks[seat.side]
        val them = e.tanks[1 - seat.side]
        val dx = seat.screenX(them.x) - seat.screenX(me.x)
        val dy = seat.screenY(them.y) - seat.screenY(me.y)
        p.aim(screenDirection = TankMath.index(dx, dy, seat.screenAim(me.aimTarget)))
        val bits = when ((step / 60) % 4) {
            0 -> if (dy > 0) TankInput.down else TankInput.up
            1 -> if (dx > 0) TankInput.right else TankInput.left
            2 -> if (dy > 0) TankInput.up else TankInput.down
            else -> if (dx > 0) TankInput.left else TankInput.right
        }
        for (bit in listOf(TankInput.up, TankInput.down, TankInput.left, TankInput.right)) p.setMove(bit, bit == bits)
        if (step % 50 == 0) p.pressFire()
    }

    @Test
    fun stickHeldWhenTheMatchEndsDoesNotDriveTheRematch() = runDesktopComposeUiTest(W, H) {
        val d = TouchDuel(this, 0)
        d.peerBot = playingPeer(d)
        d.apply(startInMs = 3_000.0)
        d.show()
        d.runUntil(600, "판 열림") { d.phase == TankDuelPhase.playing }
        // 손가락: 이동 막대를 위로 끌어 쥐고 — 판이 끝날 때까지 떼지 않는다(점수 뒤 멈춤에도).
        d.moveStick.performTouchInput {
            down(MOVE, center)
            moveBy(MOVE, stickOffset(TankInput.up, width.toFloat()))
        }
        d.frames(5)
        assertEquals(listOf(TankInput.up), d.held, "쥔 막대가 코어에 안 들어갔다")
        var n = 0
        while (n < 60 * 150 && d.me.session?.final == null) {
            d.frame()
            n += 1
        }
        assertNotNull(d.me.session?.final, "한 판이 ${60 * 150}장 안에 안 끝났다")
        val heldAtEnd = d.facts.heldMoves
        d.runUntil(60 * 20, "결과 받기") { d.me.match?.isFinished == true && d.peer.match?.isFinished == true }
        d.frames(5)
        onNodeWithTag(TankDuelTags.RESULT_CARD, useUnmergedTree = true).assertExists()
        onNodeWithTag(TankDuelTags.MOVE_STICK, useUnmergedTree = true).assertDoesNotExist()
        // 아이폰 고장 자리: 조작 띠가 결과 줄로 바뀌었는데 화면이 쥔 이동을 그대로 기억하면, 다음 판 3-2-1 의 resync 가 다시 누른다.
        assertEquals(0, d.facts.heldMoves, "막대를 쥔 채 판이 끝나 조작 띠가 빠졌는데 화면이 쥔 이동(${d.facts.heldMoves})을 기억한다")
        assertTrue(d.held.isEmpty(), "판이 끝났는데 코어 걸쇠가 이동을 쥐고 있다: ${d.held}")
        // 손가락을 뗀다 — 막대는 이미 없다(뗌 소식은 갈 곳이 없다).
        onNodeWithTag(TankDuelTags.SCREEN, useUnmergedTree = true).performTouchInput { up(MOVE) }
        // 결과 단추 잠금(뜬 뒤 1초)이 풀린다.
        d.testScope.testScheduler.advanceTimeBy(3_000)
        d.testScope.testScheduler.runCurrent()
        d.frames(90)
        assertTrue(d.me.acceptsResultButton && d.me.resultUnlocked, "결과 단추가 안 풀렸다")
        val server = d.stubs.getValue(TouchDuel.ME)
        val challengesBefore = server.count(TankDuelWire.RPC.challenge)
        onNodeWithTag(TankDuelTags.REMATCH, useUnmergedTree = true).performTouchInput { click(center) }
        d.frames(5)
        assertEquals(challengesBefore + 1, server.count(TankDuelWire.RPC.challenge), "[다시 하기]를 눌렀는데 같은 상대에게 다시 신청이 안 갔다")
        // 상대가 받았다 — 서버가 새 판을 두 기기에 건넨다. 상대는 이번 판에 가만히 있는다(맞아서 자리가 바뀌지 않게).
        d.peerBot = null
        d.newMatch(NEXT_MATCH)
        d.apply(startInMs = 3_000.0)
        d.runUntil(60, "새 판 3-2-1") { d.me.screen == DuelStage.countdown }
        d.frames(3)
        assertEquals(0, d.facts.heldMoves, "새 판 3-2-1 — 손을 안 댔는데 화면이 쥔 이동이 있다")
        assertTrue(d.held.isEmpty(), "새 판 3-2-1 — 손을 안 댔는데 코어 걸쇠가 이동을 쥐었다: ${d.held}")
        d.runUntil(600, "새 판 열림") { d.phase == TankDuelPhase.playing }
        val start = d.mine
        val startOnPeer = d.mineOnPeer
        d.frames(60)
        assertEquals(start, d.mine, "손을 안 댔는데 [다시 하기] 판에서 내 탱크가 움직였다(앞 판 쥔 값이 남았다)")
        assertEquals(start, d.mineConfirmed, "내 확정 엔진에서 내 탱크가 움직였다")
        assertEquals(startOnPeer, d.mineOnPeer, "상대 기기에서 본 내 탱크가 움직였다")
        assertTrue(d.held.isEmpty(), "새 판에서 코어 걸쇠가 이동을 쥐었다: ${d.held}")
        // ★ 기준선: 같은 새 판에서 손가락으로 쥐면 간다(시험 틀이 엔진까지 닿는다).
        d.moveStick.performTouchInput {
            down(MOVE, center)
            moveBy(MOVE, stickOffset(TankInput.up, width.toFloat()))
        }
        d.frames(45)
        assertTrue(d.mine.y < start.y - 4, "★ 기준선: 새 판에서 막대를 위로 쥐었는데 안 갔다: $start → ${d.mine}")
        d.moveStick.performTouchInput { up(MOVE) }
        d.frames(5)
        println("TANK-REMATCH 판 끝 쥔 값(끝 확정 순간)=$heldAtEnd → 결과 뒤 ${d.facts.heldMoves} · 새 판 60장 손 안 댐: $start 그대로 · 기준선 위로 쥠 → ${d.mine}")
        d.close()
    }
}
