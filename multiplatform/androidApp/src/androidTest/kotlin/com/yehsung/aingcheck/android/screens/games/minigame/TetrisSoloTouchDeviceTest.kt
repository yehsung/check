// 원본 없음 — 〔12-25 · 대표 상시 규칙 #r_xUCeHcKLSfgO〕 테트리스 **혼자 판**을 사람처럼 손가락으로 한 판 끝까지 — 창 없는 에뮬레이터 · 시스템 터치.
// 조립 셸(진짜 라우트 · 허브 · GamesMiniGameScreen)을 기기 스텁 서버(망 0)로 띄워 로그인 → 딥링크 games/tetris →
//  ① 판과 단추 셋이 모두 화면 안에 있는지(펼친 폴드 · 가로 태블릿 크기로도 돌린다)  ② 시작 카드 누름 → 출발
//  ③ 톡(시계 회전) · 옆으로 끌기 · 아래로 끌기 · [반시계] · [홀드] · [내리기]로 줄을 지우며 둔다 — 조작마다 엔진이 바뀐 것을 잰다
//  ④ 가운데에 쌓아 꼭대기에 닿아 끝남 → 결과 카드  ⑤ 결과 카드 누름 → 새 판.
// 엔진(TetrisGame)은 '눈'으로만 읽는다. 결과 줄 · 사진은 evidence/tetris-touch/. 영상은 호스트 screenrecord.
package com.yehsung.aingcheck.android.screens.games.minigame

import androidx.activity.ComponentActivity
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.android.app.AssembledStubApp
import com.yehsung.aingcheck.android.routing.AingMiniGame
import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.android.routing.RouteRequest
import com.yehsung.aingcheck.android.screens.games.ShellTouchLauncher
import com.yehsung.aingcheck.android.screens.games.SystemTouchKit
import com.yehsung.aingcheck.android.screens.messages.StubCall
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.rules.tetris.TetrisGame
import com.yehsung.aingcheck.core.rules.tetris.TetrisLayout
import com.yehsung.aingcheck.core.stores.games.GamesPlayController
import com.yehsung.aingcheck.ui.games.minigame.MiniGameScreenTags
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import kotlin.math.abs

@RunWith(AndroidJUnit4::class)
class TetrisSoloTouchDeviceTest {
    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()
    private var scenario: ActivityScenario<ComponentActivity>? = null
    private var app: AssembledStubApp? = null
    @Volatile private var activity: ComponentActivity? = null
    private val kit by lazy { SystemTouchKit(instrumentation, { activity }, "tetris-touch") }
    private var tokens = 0
    private lateinit var controller: () -> GamesPlayController

    @After
    fun tearDown() {
        kit.fingers.liftAll()
        Thread.sleep(1_500)
        instrumentation.runOnMainSync { app?.close() }
        scenario?.close()
    }

    /** 미니게임 스텁: 토큰 · 제출 · 오늘 순위(지어낸 이름) · 공개(HillSoloTouchDeviceTest 와 같다). */
    private fun routes(call: StubCall): Pair<Int, String>? = when (call.rpc) {
        "minigame_start_round" -> 200 to """{"status":"ok","token":"t${++tokens}"}"""
        "minigame_submit_score" -> 200 to """{"status":"ok","best_score":${call.field("p_score") ?: "0"},"plays":1,"improved":true}"""
        "minigame_board" -> 200 to """[{"user_id":"u-evidence-1","display_name":"지윤","best_score":2871}]"""
        "minigame_yesterday_winner" -> 200 to "[]"
        else -> if (call.path == "/rest/v1/profiles" && call.method == "GET") 200 to """[{"minigame_public":true}]""" else null
    }

    private fun game(): TetrisGame = kit.onMain { controller().tetris.copy() }

    /** 움직일 조각이 있는 순간까지(줄 지우기 · 조각 사이 텀을 넘긴다). 판이 끝났으면 null. */
    private fun ready(): TetrisGame? {
        var g = game()
        kit.waitFor(3_000) {
            g = game()
            g.isGameOver || (g.phase == TetrisGame.Phase.Running && g.active != null)
        }
        return g.takeUnless { it.isGameOver }
    }

    private data class Goal(val rotation: TetrisGame.Rotation, val column: Int, val cost: Double)

    /** 지금 조각을 놓을 가장 나은 자리: 높이 · 구멍 · 울퉁불퉁함이 작고 줄이 지워지는 곳. */
    private fun best(g: TetrisGame): Goal? {
        val piece = requireNotNull(g.active).piece
        var best: Goal? = null
        for (rotation in TetrisGame.Rotation.entries) for (column in -2 until TetrisGame.columns) {
            var at = TetrisGame.ActivePiece(piece, rotation, column, TetrisGame.spawnRow)
            if (!g.fits(at)) continue
            while (g.fits(at.copy(row = at.row + 1))) at = at.copy(row = at.row + 1)
            val filled = Array(TetrisGame.totalRows) { r -> BooleanArray(TetrisGame.columns) { c -> g.cell(r, c) != null } }
            for (cell in at.cells) filled[cell.row][cell.column] = true
            val kept = filled.filterNot { row -> row.all { it } }
            val cleared = filled.size - kept.size
            val heights = IntArray(TetrisGame.columns)
            var holes = 0
            for (c in 0 until TetrisGame.columns) {
                val top = kept.indexOfFirst { it[c] }
                if (top < 0) continue
                heights[c] = kept.size - top
                holes += (top until kept.size).count { !kept[it][c] }
            }
            val bumps = (1 until TetrisGame.columns).sumOf { abs(heights[it] - heights[it - 1]) }
            val cost = 0.51 * heights.sum() + 7.6 * holes + 0.18 * bumps - 7.6 * cleared
            if (best == null || cost < best.cost) best = Goal(rotation, column, cost)
        }
        return best
    }

    /** 손가락 뒤 엔진이 바뀔 때까지 조금 기다린다. */
    private fun changed(before: TetrisGame, same: (TetrisGame, TetrisGame) -> Boolean): Boolean = kit.waitFor(700) { !same(before, game()) }

    @Test
    fun aWholeSoloRunWithSystemTouchesThenRetry() {
        val a = AssembledStubApp(instrumentation.targetContext.filesDir, duelsEnabled = false, extra = ::routes)
        app = a
        scenario = ShellTouchLauncher.launch(a, dark = InstrumentationRegistry.getArguments().getString("dark") == "true") { activity = it }
        ShellTouchLauncher.signInByTouch(kit)
        a.requests.trySend(RouteRequest(AingRoute.MiniGame(AingMiniGame.TETRIS), accept = false))
        kit.waitTag(MiniGameScreenTags.HARD_DROP)
        kit.waitTag(MiniGameScreenTags.CANVAS)
        val hub = a.phone.games.miniGames
        assertTrue("판 토큰을 못 받았다", kit.waitFor(20_000) { kit.onMain { hub.roundToken != null } })
        Thread.sleep(1_500)
        controller = { requireNotNull(hub.controller) }
        assertEquals(MiniGameKind.tetris, kit.onMain { controller().kind })
        assertEquals("시작 전 화면이 아니다", TetrisGame.Phase.Ready, game().phase)
        kit.shot("1-start")

        // ① 판과 단추 셋이 모두 화면 안.
        val (width, height) = kit.onMain { requireNotNull(activity).window.decorView.let { it.width to it.height } }
        val canvas = kit.bounds(MiniGameScreenTags.CANVAS)
        for (tag in listOf(MiniGameScreenTags.CANVAS, MiniGameScreenTags.HOLD, MiniGameScreenTags.ROTATE, MiniGameScreenTags.HARD_DROP)) {
            val b = kit.bounds(tag)
            kit.report("fit", "$tag ${b.left.toInt()},${b.top.toInt()} – ${b.right.toInt()},${b.bottom.toInt()} · 화면 ${width}x$height")
            assertTrue("$tag 이 화면 밖이다: $b · 화면 ${width}x$height", b.left >= 0 && b.top >= 0 && b.right <= width && b.bottom <= height && b.height > 0)
        }
        val middle = canvas.center.x to canvas.center.y
        val cell = (canvas.width * TetrisLayout.cell / TetrisLayout.logicalSize.width).toFloat()

        // ② 시작 카드 누름 → 출발.
        val round = kit.onMain { controller().roundSerial }
        kit.tap(middle)
        assertTrue("시작 카드를 눌렀는데 출발하지 않았다", kit.waitFor(3_000) { game().phase == TetrisGame.Phase.Running })

        // ③ 여섯 조작을 섞어 줄을 지운다.
        val used = linkedMapOf("톡" to 0, "옆 끌기" to 0, "아래 끌기" to 0, "반시계" to 0, "홀드" to 0, "내리기" to 0)
        val missed = mutableListOf<String>()
        val holds = mutableListOf<Long>()
        fun count(name: String, worked: Boolean) {
            used[name] = used.getValue(name) + 1
            if (!worked) missed += name
        }
        var pieces = 0
        while (pieces < 60 && (pieces < 24 || game().lines < 2 || used.values.any { it == 0 })) {
            var g = ready() ?: break
            if (pieces % 9 == 4 && !g.holdUsed) {
                kit.tapTag(MiniGameScreenTags.HOLD)
                count("홀드", changed(g) { x, y -> x.holdUsed == y.holdUsed })
                g = ready() ?: break
            }
            val goal = best(g) ?: break
            if (goal.rotation.rawValue == 3) {
                kit.tapTag(MiniGameScreenTags.ROTATE)
                count("반시계", changed(g) { x, y -> x.active?.rotation == y.active?.rotation })
            } else {
                repeat(goal.rotation.rawValue) {
                    val before = game()
                    kit.tap(middle)
                    val hold = kit.fingers.lastHoldMs
                    val turned = changed(before) { x, y -> x.active?.rotation == y.active?.rotation }
                    holds += hold
                    if (!turned) {
                        val late = kit.waitFor(1_500) { before.active?.rotation != game().active?.rotation }
                        kit.report("miss", "톡 ${holds.size}번째 안 돎 · 누른 길이 ${hold}ms(앱은 250ms 넘으면 톡으로 안 침) · 1.5초 더 기다리니 ${if (late) "늦게 돎" else "끝내 안 돎"} · ${before.active} → ${game().active}")
                    }
                    count("톡", turned)
                }
            }
            g = ready() ?: break
            val dx = goal.column - requireNotNull(g.active).column
            if (dx != 0) {
                val reach = (abs(dx) + 0.4f) * cell * if (dx > 0) 1 else -1
                val from = middle.first - reach / 2 to middle.second
                kit.fingers.press(FINGER, from)
                kit.fingers.slide(FINGER, from, from.first + reach to from.second, 90L + 25L * abs(dx))
                kit.fingers.lift(FINGER)
                count("옆 끌기", changed(g) { x, y -> x.active?.column == y.active?.column })
            }
            if (pieces % 7 == 3) {
                g = ready() ?: break
                val top = middle.first to middle.second - 2 * cell
                kit.fingers.press(FINGER, top)
                kit.fingers.slide(FINGER, top, top.first to top.second + 3.4f * cell, 160)
                kit.fingers.lift(FINGER)
                val was = requireNotNull(g.active).row
                count("아래 끌기", (game().active?.row ?: Int.MAX_VALUE) >= was + 3)
            }
            val drops = kit.onMain { controller().hardDropSerial }
            kit.tapTag(MiniGameScreenTags.HARD_DROP)
            count("내리기", kit.waitFor(700) { kit.onMain { controller().hardDropSerial } > drops })
            pieces += 1
            if (pieces == 8 || pieces == 20) kit.shot("2-play-$pieces")
        }
        val played = game()
        kit.report("holds", "톡 누른 길이(ms) $holds")
        kit.report("play", "조각 $pieces · 줄 ${played.lines} · 점수 ${played.score} · 쓴 조작 $used · 안 들은 것 $missed")
        assertTrue("쓰지 않은 조작이 있다: $used", used.values.all { it > 0 })
        assertTrue("손가락이 엔진까지 안 간 조작이 있다: $missed · 쓴 조작 $used", missed.isEmpty())
        assertTrue("줄을 하나도 못 지웠다", played.lines >= 1)

        // ④ 가운데에만 쌓아 끝낸다.
        var stacked = 0
        while (stacked < 40 && ready() != null) {
            kit.tapTag(MiniGameScreenTags.HARD_DROP)
            stacked += 1
            Thread.sleep(150)
        }
        assertTrue("꼭대기에 닿았는데 결과 카드가 안 선다: ${game().phase}", kit.waitFor(4_000) { game().phase == TetrisGame.Phase.Result })
        Thread.sleep(1_200)
        kit.shot("3-result")
        val end = game()
        assertTrue("판 끝 신호가 없다", kit.onMain { controller().gameOverSerial } >= 1)
        kit.report("over", "더 쌓은 조각 $stacked · 끝 점수 ${end.score} · 줄 ${end.lines}")

        // ⑤ 결과 카드 누름 → 새 판.
        kit.tap(middle)
        assertTrue("결과 카드를 눌렀는데 새 판이 안 열렸다: ${game().phase}", kit.waitFor(3_000) { game().phase == TetrisGame.Phase.Running })
        assertEquals("새 판인데 줄 수가 남았다", 0, game().lines)
        assertTrue("판 번호가 안 올랐다", kit.onMain { controller().roundSerial } > round)
        kit.shot("4-retry")
        kit.report("retry", "결과 카드 손가락 → 새 판")
    }

    private companion object {
        const val FINGER = 0
    }
}
