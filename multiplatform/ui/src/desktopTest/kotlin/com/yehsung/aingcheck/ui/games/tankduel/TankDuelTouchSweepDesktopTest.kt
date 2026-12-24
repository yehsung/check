@file:OptIn(ExperimentalTestApi::class)
// 원본 없음 — 12-21 폰 조작 훑기(탱크 1:1 '안 움직임' 고장 #d_QTeHg0KMNYRG 고친 뒤 · 대표 상시 규칙 #r_xIFgOU2arRYq).
// TankDuelTouchPlayDesktopTest(고침 시험 넷)가 안 본 남은 손짓을 같은 틀(TouchDuel — 진짜 화면 · 두 스토어 · 메모리 입력 채널)로 잰다.
//  ① 이동 막대 네 방향 + 대각선 — 떼지 않고 위 → 아래 → 오른 → 왼 → 오른위로 옮겨 가며, 엔진의 내 탱크가 그 쪽으로 간다(대각선은 두 비트를 함께 쥔다).
//  ② 겨눔 막대를 밖으로 끌었다가 가운데로 되돌려 떼면 쏘지 않는다(취소) — 포탑은 돌아간 그대로.
//  ③ [기권] → 가운데 상자 [기권] → 서버 기권 부름이 간다. [취소]는 아무것도 안 보낸다.
package com.yehsung.aingcheck.ui.games.tankduel

import com.yehsung.aingcheck.ui.games.duel.DuelLeaveTags
import com.yehsung.aingcheck.core.stores.tankduel.TankDuelText
import kotlinx.serialization.json.JsonObject
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.click
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.runDesktopComposeUiTest
import com.yehsung.aingcheck.core.rules.minigame.tank.TankInput
import com.yehsung.aingcheck.core.rules.minigame.tankduel.TankDuelPhase
import com.yehsung.aingcheck.core.wire.games.TankDuelWire
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class TankDuelTouchSweepDesktopTest {
    private companion object {
        const val W = 390
        const val H = 844
    }

    // MARK: ① 네 방향 + 대각선

    @Test
    fun moveStickDrivesAllFourDirectionsAndTheDiagonal() = runDesktopComposeUiTest(W, H) {
        val d = TouchDuel(this, 0)
        d.apply(startInMs = 3_000.0)
        d.show()
        d.runUntil(600, "판 열림") { d.phase == TankDuelPhase.playing }
        d.frames(5)
        val start = d.mine
        d.moveStick.performTouchInput {
            down(MOVE, center)
            moveBy(MOVE, stickOffset(TankInput.up, width.toFloat()))
        }
        d.frames(40)
        assertTrue(d.mine.y < start.y - 4, "이동 막대를 위로 끌었는데 탱크가 위로 안 갔다: $start → ${d.mine}")
        for ((bits, name) in listOf(TankInput.down to "아래", TankInput.right to "오른", TankInput.left to "왼")) {
            val prev = d.mine
            d.moveStick.performTouchInput { moveTo(MOVE, center + stickOffset(bits, width.toFloat())) }
            d.frames(40)
            val now = d.mine
            val ok = when (bits) {
                TankInput.down -> now.y > prev.y + 4
                TankInput.right -> now.x > prev.x + 4
                else -> now.x < prev.x - 4
            }
            assertTrue(ok, "이동 막대를 $name 으로 옮겼는데 탱크가 그 쪽으로 안 갔다: $prev → $now (코어 걸쇠 ${d.held} · 화면 쥔 비트 ${d.facts.heldMoves})")
            assertEquals(listOf(bits), d.held, "$name — 코어 걸쇠에 그 방향 하나만 쥐어야 한다")
        }
        // 대각선(오른위): 두 비트를 함께 쥐고 탱크는 멈추지 않는다.
        d.moveStick.performTouchInput { moveTo(MOVE, center + stickOffset(TankInput.up or TankInput.right, width.toFloat())) }
        d.frames(3)
        assertEquals(setOf(TankInput.up, TankInput.right), d.held.toSet(), "대각선 막대 — 코어 걸쇠가 위 · 오른을 함께 쥐지 않았다: ${d.held}")
        val diagStart = d.mine
        d.frames(40)
        assertTrue(d.mine != diagStart, "대각선으로 쥔 막대 — 탱크가 멈췄다: $diagStart")
        d.moveStick.performTouchInput { up(MOVE) }
        d.frames(10)
        assertTrue(d.held.isEmpty(), "떼면 코어 걸쇠가 빈다: ${d.held}")
        println("TANK-SWEEP 네 방향 OK · 대각선 $diagStart → ${d.mine} (걸쇠 위+오른)")
        d.close()
    }

    // MARK: ② 겨눔 취소

    @Test
    fun aimDraggedOutAndBackToTheCentreCancelsTheShot() = runDesktopComposeUiTest(W, H) {
        val d = TouchDuel(this, 0)
        d.apply(startInMs = 3_000.0)
        d.show()
        d.runUntil(600, "판 열림") { d.phase == TankDuelPhase.playing }
        d.frames(10)
        val shells = d.confirmed.nextShellId
        val aim0 = d.confirmed.tanks[0].aimTarget
        d.aimStick.performTouchInput {
            down(AIM, center)
            moveBy(AIM, stickOffset(TankInput.left, width.toFloat()))
        }
        d.frames(20)
        val aimed = d.confirmed.tanks[0].aimTarget
        assertTrue(aimed != aim0, "겨눔 막대를 왼쪽으로 끌었는데 포탑 목표가 그대로다")
        d.aimStick.performTouchInput { moveTo(AIM, center) }
        d.frames(3)
        d.aimStick.performTouchInput { up(AIM) }
        d.frames(20)
        assertEquals(shells, d.confirmed.nextShellId, "밖으로 끌었다 가운데로 되돌려 뗐는데 쏘았다(취소가 안 됨)")
        assertEquals(aimed, d.confirmed.tanks[0].aimTarget, "취소했는데 포탑 목표가 바뀌었다")
        // ★ 기준선: 같은 판에서 끌었다 그대로 떼면 쏜다.
        d.aimStick.performTouchInput {
            down(AIM, center)
            moveBy(AIM, stickOffset(TankInput.left, width.toFloat()))
        }
        d.frames(5)
        d.aimStick.performTouchInput { up(AIM) }
        d.frames(20)
        assertTrue(d.confirmed.nextShellId > shells, "★ 기준선: 끌었다 그대로 떼면 쏜다")
        d.close()
    }

    // MARK: ③ 기권

    @Test
    fun resignButtonAndConfirmSendTheResignAndCancelSendsNothing() = runDesktopComposeUiTest(W, H) {
        val d = TouchDuel(this, 1)
        d.apply(startInMs = 3_000.0)
        d.show()
        d.runUntil(600, "판 열림") { d.phase == TankDuelPhase.playing }
        d.frames(5)
        val server = d.stubs.getValue(TouchDuel.ME)
        onNodeWithTag(TankDuelTags.RESIGN, useUnmergedTree = true).performTouchInput { click(center) }
        d.frames(3)
        onNodeWithTag(TankDuelTags.RESIGN_SHEET, useUnmergedTree = true).assertExists()
        onNodeWithTag(TankDuelTags.RESIGN_CANCEL, useUnmergedTree = true).performTouchInput { click(center) }
        d.frames(3)
        onNodeWithTag(TankDuelTags.RESIGN_SHEET, useUnmergedTree = true).assertDoesNotExist()
        assertEquals(0, server.count(TankDuelWire.RPC.resign), "[취소]를 눌렀는데 기권이 갔다")
        onNodeWithTag(TankDuelTags.RESIGN, useUnmergedTree = true).performTouchInput { click(center) }
        d.frames(3)
        onNodeWithTag(TankDuelTags.RESIGN_CONFIRM, useUnmergedTree = true).performTouchInput { click(center) }
        d.frames(5)
        assertEquals(1, server.count(TankDuelWire.RPC.resign), "[기권]을 확인했는데 서버 기권이 안 갔다")
        d.close()
    }

    // MARK: ④ 서버에 닿지 않을 때 나가기(판 20 · 종합 검토 12-23 — 판 도중 끊기면 '판정 중…'에 갇혔다)

    @Test
    fun whenTheServerIsUnreachableTheResignSaysWhyAndBackStillLeaves() = runDesktopComposeUiTest(W, H) {
        val d = TouchDuel(this, 0)
        d.apply(startInMs = 3_000.0)
        d.show()
        d.runUntil(600, "판 열림") { d.phase == TankDuelPhase.playing }
        d.frames(5)
        // 서버가 기권을 받지 못한다(스텁에 답이 없다 = 실패).
        onNodeWithTag(TankDuelTags.RESIGN, useUnmergedTree = true).performTouchInput { click(center) }
        d.frames(3)
        onNodeWithTag(TankDuelTags.RESIGN_CONFIRM, useUnmergedTree = true).performTouchInput { click(center) }
        d.runUntil(120, "기권 실패 줄") { d.facts.resignNotice != null }
        d.frames(2)
        onNodeWithTag(DuelLeaveTags.RESIGN_FAILED, useUnmergedTree = true).assertExists("[기권]이 말없이 실패했다")
        assertEquals(TankDuelText.checkConnection, d.facts.resignNotice)
        assertTrue(d.me.match?.isFinished == false)
        // 머리의 뒤로 → 먼저 묻는다 → [취소]면 머물고 → [나가기]면 나간다.
        onNodeWithContentDescription("뒤로").performTouchInput { click(center) }
        d.frames(40)
        assertEquals(0, d.backs, "묻지 않고 나갔다")
        onNodeWithTag(DuelLeaveTags.CANCEL, useUnmergedTree = true).performTouchInput { click(center) }
        d.frames(40)
        assertEquals(0, d.backs)
        onNodeWithContentDescription("뒤로").performTouchInput { click(center) }
        d.frames(40)
        onNodeWithTag(DuelLeaveTags.LEAVE, useUnmergedTree = true).performTouchInput { click(center) }
        d.frames(3)
        assertEquals(1, d.backs, "인터넷이 끊긴 판에서 나갈 수 없다")
        assertEquals(2, d.stubs.getValue(TouchDuel.ME).count(TankDuelWire.RPC.resign), "[나가기]는 뒤에서 기권을 한 번 보낸다(앞의 하나는 [기권])")
        assertTrue(d.me.session == null && !d.me.framesJoined, "떠난 판을 앱이 계속 돌린다")
        d.close()
    }

    @Test
    fun whileOnlyTheResultIsAwaitedBackLeavesWithoutAsking() = runDesktopComposeUiTest(W, H) {
        val d = TouchDuel(this, 0)
        d.apply(startInMs = 3_000.0)
        d.show()
        d.runUntil(600, "판 열림") { d.phase == TankDuelPhase.playing }
        d.finals[TouchDuel.ME] = JsonObject(emptyMap())
        d.apply(startInMs = -5_000.0)
        d.frames(5)
        assertTrue(d.facts.awaitsResult && !d.me.canResign, "기준선: 결과만 기다리는 판")
        onNodeWithContentDescription("뒤로").performTouchInput { click(center) }
        d.frames(3)
        assertEquals(1, d.backs, "'결과 확인 중'에서 나갈 수 없다")
        assertEquals(0, d.stubs.getValue(TouchDuel.ME).count(TankDuelWire.RPC.resign), "이미 끝까지 둔 판에 기권을 보냈다")
        d.close()
    }
}
