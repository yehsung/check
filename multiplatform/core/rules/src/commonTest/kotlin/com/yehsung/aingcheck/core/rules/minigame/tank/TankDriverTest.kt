// 원본: Tests/checkTests/TankEngineTests.swift @ c486406c 의 TankDriverTests(화면 구동기 · 판 좌표 · 막대) + Kotlin 몫(사본 · 화면 상태 기계)
package com.yehsung.aingcheck.core.rules.minigame.tank

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

class TankDriverTest {
    private fun near(a: Double, b: Double) = (if (a > b) a - b else b - a) < 1e-9

    @Test
    fun stepClampsFrameToThreeTicks() {
        val g = TankGame(3uL, 1)
        g.step(1.0)
        assertEquals(0, g.engine.tickNo, "준비 단계는 흐르지 않는다")
        g.start()
        g.step(1.0)
        assertEquals(3, g.engine.tickNo)
        g.step(0.02)
        assertTrue(g.engine.tickNo == 4 && near(g.acc, 0.2), "acc ${g.acc}")
        g.step(0.02)
        assertEquals(5, g.engine.tickNo)
        g.step(-1.0)
        g.step(Double.NaN)
        assertEquals(5, g.engine.tickNo)
    }

    @Test
    fun inputLatchOnePressPerTick() {
        val g = TankGame(3uL, 1)
        g.moveBits = TankInput.left or 16
        g.aim = -1
        g.pressFire()
        g.pressFire()
        g.pressMine()
        assertEquals(TankInput.make(move = TankInput.left, aim = 255, fire = true, mine = true), g.nextInput())
        assertEquals(TankInput.make(move = TankInput.left, aim = 255, fire = true), g.nextInput())
        assertEquals(TankInput.make(move = TankInput.left, aim = 255), g.nextInput())
        g.pressFire()
        g.releaseAll()
        g.aim = null
        assertEquals(0, g.nextInput())
    }

    @Test
    fun interpolationBetweenPreviousAndNow() {
        val g = TankGame(3uL, 1)
        g.start()
        repeat(31) { g.step(0.05) } // 소개 90틱 넘김
        assertEquals(TankPhase.PLAYING, g.engine.phase)
        g.moveBits = TankInput.right
        g.step(0.025)
        val before = g.previous.tanks[0].x
        val now = g.engine.tanks[0].x
        assertEquals(41, now - before)
        val p = g.drawPosition(0)
        assertTrue(near(p.first, before + 41 * g.acc) && g.acc > 0.4 && g.acc < 0.6)
    }

    @Test
    fun boardGeometryAndSticks() {
        val l = TankBoardGeometry.logical(1024.0, 2048.0)
        assertTrue(l.first == 25.0 && l.second == 74.0)
        assertEquals(Pair(1024, 2048), TankBoardGeometry.units(25.0, 74.0))
        assertTrue(TankBoardGeometry.boardWidth == 286.0 && TankBoardGeometry.boardHeight == 242.0)
        val me = TankUnit(TankKind.ME, 6656, 5632)
        val c = TankBoardGeometry.logical(6656.0, 5632.0)
        assertEquals(0, TankBoardGeometry.aimIndex(me, c.first + 50, c.second, 7))
        assertEquals(192, TankBoardGeometry.aimIndex(me, c.first, c.second - 50, 7))
        assertEquals(7, TankBoardGeometry.aimIndex(me, c.first, c.second, 7))
        // 화면 좌표 끝(±2²⁴)에서도 방향 번호의 곱이 넘치지 않는다(Long)
        assertEquals(0, TankBoardGeometry.aimIndex(me, 1e300, 30 + 5632.0 * 22 / 1024, 9))
        assertEquals(TankInput.right, TankBoardGeometry.stickMoveBits(Double.POSITIVE_INFINITY, 0.0, 40.0))
        assertEquals(0, TankBoardGeometry.stickMoveBits(Double.NaN, 0.0, 40.0))
        assertEquals(192, TankBoardGeometry.stickAim(0.0, Double.NEGATIVE_INFINITY, 40.0))
        assertEquals(0, TankBoardGeometry.stickMoveBits(10.0, 0.0, 40.0))
        assertEquals(TankInput.right, TankBoardGeometry.stickMoveBits(30.0, 0.0, 40.0))
        assertEquals(TankInput.down, TankBoardGeometry.stickMoveBits(0.0, 30.0, 40.0))
        assertEquals(TankInput.left or TankInput.up, TankBoardGeometry.stickMoveBits(-30.0, -30.0, 40.0))
        assertEquals(TankInput.right, TankBoardGeometry.stickMoveBits(30.0, -12.0, 40.0))
        assertEquals(TankInput.right or TankInput.up, TankBoardGeometry.stickMoveBits(30.0, -13.0, 40.0))
        assertNull(TankBoardGeometry.stickAim(5.0, 5.0, 40.0))
        assertEquals(192, TankBoardGeometry.stickAim(0.0, -30.0, 40.0))
    }

    /**
     * Swift 는 값 복사 — Kotlin copy() 는 깊은 사본이어야 한다(사본을 돌려도 원본 지문이 그대로, 같은 입력이면 같은 지문).
     * 장면: 적 하나는 벽 안에 갇혀(나를 못 봄) 판이 끝나지 않고, 나는 왼쪽으로 가며 오른쪽으로 쏜다(제 포탄에 안 맞는다) — 그 포탄이 7번째 줄 깨지는 블록을 사본 쪽에서만 깬다 — 나 · 포탄 · 지뢰 · 끈끈이가 사본 쪽에서만 움직여야 한다.
     */
    @Test
    fun copyIsDeep() {
        val rows = listOf(
            "BBB..........", "BzB..........", "BBB..........", ".............", ".............", ".............",
            ".............", "...........P.", "......@......", ".............", ".............",
        )
        val g = TankEngine(0xA11CEuL, 1, mapOf(1 to TankStageDef(1, "장면", rows)))
        g.start()
        g.phase = TankPhase.PLAYING
        g.phaseLeft = 0
        g.sticky += TankSticky(110, 600, 1)
        // 지뢰는 판 오른쪽 아래 구석(내 포탄 길 · 터짐 범위 밖) — 내 발밑에 두면 오른쪽으로 쏜 포탄이 지나며 터뜨려 내가 맞는다.
        g.mines += TankMine(g.nextMineId, 0, 12_800, 10_500, 240)
        g.nextMineId += 1
        repeat(30) { g.tick(TankInput.make(move = TankInput.up, aim = 0, fire = it % 13 == 0)) }
        assertEquals(TankPhase.PLAYING, g.phase)
        val fp = g.fingerprint
        val c = g.copy()
        assertEquals(fp, c.fingerprint)
        repeat(90) { c.tick(TankInput.make(move = TankInput.left, aim = 0, fire = true)) }
        assertEquals(TankPhase.PLAYING, c.phase, "사본이 판을 끝냈다 — 장면이 약하다")
        assertEquals(fp, g.fingerprint, "사본을 돌렸더니 원본이 바뀌었다(얕은 사본)")
        assertNotEquals(fp, c.fingerprint)
        val d = g.copy()
        repeat(90) { g.tick(TankInput.make(move = TankInput.left, aim = 0, fire = true)) }
        repeat(90) { d.tick(TankInput.make(move = TankInput.left, aim = 0, fire = true)) }
        assertEquals(g.fingerprint, d.fingerprint)
        assertEquals(c.fingerprint, d.fingerprint)
    }

    @Test
    fun screenStateMachine() {
        val s = TankScreen.ready(6)
        assertEquals(TankPhase.READY, s.phase)
        assertEquals(6, s.engine.startStage)
        assertEquals(TankHUD.ready(6), s.hud)
        assertEquals(emptyList(), s.frame(0.05, frozen = false), "시작 카드에서는 시간이 안 흐른다")
        // 얼어 있으면 시작도 안 된다 · 막혀 있으면(그룹 게임 막기) 시작 안 됨
        assertEquals(emptyList(), s.keys(0, 1, 6, frozen = true, seed = 5uL, best = 0, blocked = false))
        assertEquals(emptyList(), s.keys(0, 1, 6, frozen = false, seed = 5uL, best = 0, blocked = true))
        assertEquals(listOf<TankScreenNote>(TankScreenNote.Playing(true)), s.keys(0, 1, 6, frozen = false, seed = 5uL, best = 0, blocked = false))
        assertEquals(6, s.engine.stage, "기본 = 이어하기 자리")
        assertEquals(emptyList(), s.frame(0.05, frozen = true))
        assertEquals(0, s.engine.tickNo, "얼어 있으면 틱이 안 돈다")
        s.frame(0.05, frozen = false)
        assertEquals(3, s.engine.tickNo)
        assertEquals(
            listOf(TankScreenNote.Finished(0), TankScreenNote.Playing(false)),
            s.interrupt(),
        )
        assertEquals(emptyList(), s.interrupt(), "결과는 판마다 한 번")
        assertEquals("깬 판 없음", TankResultText.title(s.engine.score))

        // 6번째 판에 새로 들어서는 틱에 이어하기 알림 · 깬 판이 늘면 점수 알림
        val e = TankEngine(9uL, 5)
        e.start()
        e.phase = TankPhase.CLEARED
        e.phaseLeft = 1
        e.cleared = 5
        e.clearGroupTicks = 600
        val t = TankScreen.of(e, bestAtStart = 0)
        val notes = t.frame(0.02, frozen = false)
        assertEquals(listOf<TankScreenNote>(TankScreenNote.Checkpoint(6)), notes)
        assertEquals(TankHUD.Mine.Ready, t.hud.mine)
        assertEquals("5번째 판 · 0:10.0", TankScoreText.score(t.engine.score))
        assertEquals("1~5번째 0:10.0 · 신기록!", TankResultText.subtitle(t.engine.score, 0))
    }

    @Test
    fun hullAnglesUseAxisTable() {
        assertEquals(0.0, TankScreen.angle(41, 0))
        assertEquals(TankScreen.angle(0, 41), 1.5707963267948966)
        assertEquals(TankScreen.angle(-29, -29), -2.356194490192345)
        assertEquals(TankScreen.angle(-29, 29), 2.356194490192345)
        assertEquals(TankScreen.angle(-41, 0), 3.141592653589793)
        assertEquals(TankScreen.angle(29, -29), -0.7853981633974483)
        assertEquals(TankScreen.angle(41, 20), 0.0, "한 틱 20u 비켜 가기는 대각선이 아니다")
        assertEquals(TankScreen.axisAngle(32), TankScreen.axisAngle(64))
        assertEquals("그룹이 막아 둔 게임", TankGroupBlock.lockedAccessibility)
        assertEquals("tank", TankGroupBlock.key)
    }
}
