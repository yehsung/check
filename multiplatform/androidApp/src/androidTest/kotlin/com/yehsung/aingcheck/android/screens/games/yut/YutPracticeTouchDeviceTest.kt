// 원본 없음 — 〔12-22 · 대표 상시 규칙 #r_xUCeHcKLSfgO〕 아잉 윷놀이 **연습판**을 사람처럼 손가락으로 한 판 끝까지 — 창 없는 에뮬레이터 · 시스템 터치.
// 조립 셸(진짜 라우트 · 게임 탭 · 허브 · GamesYutScreen)을 기기 스텁 서버(망 0 · 지어낸 이름)로 띄워 로그인(손가락 + 키 이벤트) → 게임 탭 → 윷놀이 칸 손가락 →
// 로비 [연습] 손가락 → [윷 던지기] → (결과가 둘이면 결과 칩) → 빛나는 말(판 위) 또는 기다리는 말(자리 카드) → 도착 고리 또는 같은 말 한 번 더 →
// 컴퓨터 차례는 컴퓨터가 둔다 → 끝 카드 → [다시 하기] → [나가기] → 로비. 판(스토어)은 '눈'으로만 읽는다. 연습 던지기 값만 씨앗으로 고정한다(되풀이할 수 있게).
// 사람 박자: 던진 뒤 0.4초 · 옮긴 뒤 1.3초(말이 길을 따라 가는 움직임을 본 뒤) — GamesYutTouchPlayDesktopTest 와 같은 까닭.
package com.yehsung.aingcheck.android.screens.games.yut

import android.os.SystemClock
import androidx.activity.ComponentActivity
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.android.app.AssembledStubApp
import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.android.routing.RouteRequest
import com.yehsung.aingcheck.android.screens.games.ShellTouchLauncher
import com.yehsung.aingcheck.android.screens.games.SystemTouchKit
import com.yehsung.aingcheck.android.screens.messages.StubCall
import com.yehsung.aingcheck.core.rules.yut.YutPhase
import com.yehsung.aingcheck.core.stores.games.GamesDestination
import com.yehsung.aingcheck.core.stores.yut.YutScreen
import com.yehsung.aingcheck.core.stores.yut.YutStore
import com.yehsung.aingcheck.ui.games.yut.YutTags
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import com.yehsung.aingcheck.core.session.app.SessionClock

@RunWith(AndroidJUnit4::class)
class YutPracticeTouchDeviceTest {
    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()
    private var scenario: ActivityScenario<ComponentActivity>? = null
    private var app: AssembledStubApp? = null
    @Volatile private var activity: ComponentActivity? = null
    private val kit by lazy { SystemTouchKit(instrumentation, { activity }, "yut-touch") }

    @After
    fun tearDown() {
        kit.fingers.liftAll()
        Thread.sleep(1_500)
        instrumentation.runOnMainSync { app?.close() }
        scenario?.close()
    }

    /** 스텁 서버 시계 = 조립 앱과 같은 데모 기준 시각 + 기기 단조 시계(구조 시험 R2: 벽시계는 앱 조립 지점에서만). */
    private val clockT0 = SystemClock.elapsedRealtime()
    private fun serverNowMs(): Long = (SessionClock.demoInstant.timeIntervalSince1970 * 1_000).toLong() + (SystemClock.elapsedRealtime() - clockT0)

    /** 윷 로비 · 순위 스텁(지어낸 사람 하나 · 방 없음). */
    private fun routes(call: StubCall): Pair<Int, String>? = when (call.rpc) {
        "yut_lobby" -> 200 to """{"status":"ok","server_now_ms":${serverNowMs()},"pieces_per_side":4,"room_ttl_seconds":600,""" +
            """"decision_ms":15000,"max_invites":6,"invites":[],"public_rooms":[],"me":{"room":null,"record":{"wins":0,"games":0},"active_match_id":null},""" +
            """"users":[{"user_id":"0000000c-0000-4000-8000-0000000000c3","display_name":"윷친구","center":"seoul","capable":true,"in_match":false,""" +
            """"team_ids":[],"character":null,"avatar_url":null,"focus_mode":false,"is_working":true,"status_message":null,"badge":null}]}"""
        "yut_ranking" -> 200 to """{"status":"ok","me":{"rank":null,"wins":0,"games":0},"rows":[]}"""
        else -> null
    }

    private fun yut(): YutStore = requireNotNull(app!!.phone.games.yut) { "윷 스토어가 없다" }

    private data class Look(
        val screen: YutScreen, val hasTable: Boolean, val finished: Boolean, val myTurn: Boolean, val phase: YutPhase?, val pending: Int,
        val side: Int, val turnSeat: Int?, val gameHash: Int?, val winner: Int?, val mySide: Int?,
    )

    private fun look(): Look = kit.onMain {
        val y = yut()
        val t = y.table
        Look(
            y.screen, t != null, t?.isFinished == true, t?.isMyTurn == true, t?.game?.phase, t?.game?.pending?.size ?: 0, t?.mySide ?: 0,
            t?.game?.turnSeat, y.practice?.game?.hashCode(), t?.game?.winnerSide, t?.mySide,
        )
    }

    private fun gameNow(): Any? = kit.onMain { yut().practice?.game }

    private fun enabled(tag: String): Boolean = kit.nodeOrNull(tag)?.let { !it.disabled } == true

    /** 꼬리표가 화면(내비 막대 위)에 들 때까지 손가락으로 위로 민다. */
    private fun scrollIntoView(tag: String) {
        val height = kit.onMain { activity!!.window.decorView.height }
        repeat(8) {
            val n = kit.nodeOrNull(tag)
            if (n != null && n.bounds.bottom < height - 200 && n.bounds.top > 150) return
            val x = kit.onMain { activity!!.window.decorView.width } / 2f
            kit.fingers.press(SWIPE, x to height * 0.70f)
            kit.fingers.slide(SWIPE, x to height * 0.70f, x to height * 0.35f, durationMs = 350)
            Thread.sleep(80)
            kit.fingers.lift(SWIPE)
            Thread.sleep(700)
        }
    }

    @Test
    fun aWholePracticeGamePlayedWithSystemTouches() {
        val a = AssembledStubApp(instrumentation.targetContext.filesDir, duelsEnabled = false, extra = ::routes)
        app = a
        scenario = ShellTouchLauncher.launch(a, dark = true) { activity = it }
        ShellTouchLauncher.signInByTouch(kit)
        var seed = 20_261_222uL
        kit.onMain {
            yut().practiceRoll = {
                seed = seed * 6364136223846793005uL + 1442695040888963407uL
                ((seed shr 33) % 16uL).toInt()
            }
        }

        // 게임 탭 → 윷놀이 칸 손가락 → 로비.
        a.requests.trySend(RouteRequest(AingRoute.Games, accept = false))
        val tile = "games.hub.tile.yut"
        Thread.sleep(2_000)
        repeat(6) { if (!kit.exists(tile)) scrollIntoView(tile) }
        kit.shot("1-hub")
        val byTile = kit.exists(tile)
        if (byTile) {
            scrollIntoView(tile)
            kit.tapTag(tile)
        } else {
            // 칸이 안 보이면(허브 선반 밖) 허브 칸이 부르는 같은 길(GamesRouter.present(Yut))로 연다 — 결과 줄에 적는다.
            kit.onMain { a.phone.games.context.router.present(GamesDestination.Yut) }
        }
        kit.waitTag(YutTags.LOBBY, 20_000)
        Thread.sleep(1_000)
        kit.report("enter", if (byTile) "게임 탭 → 윷놀이 칸 손가락 → 로비" else "게임 탭에서 윷놀이 칸을 못 찾음 → GamesRouter.present(Yut) 로 로비")

        // [연습] 손가락.
        scrollIntoView(YutTags.PRACTICE)
        kit.shot("2-lobby")
        kit.tapTag(YutTags.PRACTICE)
        assertTrue("[연습]을 눌렀는데 판이 안 섰다: ${look()}", kit.waitFor(5_000) { look().screen == YutScreen.playing && look().hasTable })
        Thread.sleep(800)
        kit.shot("3-board")

        var throws = 0
        var boardTaps = 0
        var enterTaps = 0
        var ringTaps = 0
        var secondTaps = 0
        var chipTaps = 0
        var botTurns = 0
        var lastTurnSeat: Int? = -1
        var stuckSince: Long? = null
        var botGame: Any? = null
        var botSince = SystemClock.uptimeMillis()
        var shots = 0
        var nextShot = SystemClock.uptimeMillis() + 20_000
        val begin = SystemClock.uptimeMillis()
        while (SystemClock.uptimeMillis() - begin < 300_000) {
            val l = look()
            if (!l.hasTable || l.finished) break
            if (l.turnSeat != lastTurnSeat) {
                if (!l.myTurn) botTurns += 1
                lastTurnSeat = l.turnSeat
            }
            var acted = false
            if (l.myTurn && l.phase == YutPhase.throwing && enabled(YutTags.THROW)) {
                val before = gameNow()
                kit.tapTag(YutTags.THROW)
                assertTrue("[윷 던지기]를 눌렀는데 판이 안 바뀌었다", kit.waitFor(2_000) { gameNow() != before })
                throws += 1
                acted = true
                Thread.sleep(400)
            } else if (l.myTurn && l.phase == YutPhase.moving) {
                if (l.pending > 1 && chipTaps < 4 && enabled(YutTags.pending(1))) {
                    kit.tapTag(YutTags.pending(1))
                    chipTaps += 1
                    Thread.sleep(300)
                }
                val tokens = kit.nodes { it.startsWith("yut.token.${l.side}.") }.filter { it.clickable }
                val enter = kit.nodeOrNull(YutTags.ENTER)
                val target = when {
                    tokens.isNotEmpty() && (boardTaps <= enterTaps || enter == null) -> tokens.first().also { boardTaps += 1 }
                    enter != null -> enter.also { enterTaps += 1 }
                    else -> null
                }
                if (target != null) {
                    val before = gameNow()
                    kit.tap(target.center)
                    Thread.sleep(250)
                    val ring = kit.nodeOrNull(YutTags.CONFIRM)
                    var how = "없음"
                    if (ring != null && ringTaps <= secondTaps) {
                        kit.tap(ring.center)
                        ringTaps += 1
                        how = "고리"
                    } else {
                        val again = kit.nodeOrNull(target.tag)
                        if (again != null) {
                            kit.tap(again.center)
                            secondTaps += 1
                            how = "두 번"
                        }
                    }
                    assertTrue(
                        "말을 눌러 옮겼는데 판이 안 바뀌었다(${target.tag} · 둘째 $how · ${look()})",
                        kit.waitFor(2_000) { gameNow() != before },
                    )
                    acted = true
                    Thread.sleep(1_300)
                }
            }
            if (l.myTurn && !acted) {
                val since = stuckSince ?: SystemClock.uptimeMillis().also { stuckSince = it }
                assertTrue("내 차례인데 6초 동안 누를 곳이 없다 — ${look()}", SystemClock.uptimeMillis() - since < 6_000)
            } else if (!l.myTurn) {
                // 컴퓨터 차례가 20초 동안 판을 안 바꾸면 멈춘 것이다(한 걸음 지연은 1초 안팎) — 5분 기다리지 않고 화면 수명 깃발을 적고 멈춘다.
                val now = gameNow()
                if (now != botGame) { botGame = now; botSince = SystemClock.uptimeMillis() }
                if (SystemClock.uptimeMillis() - botSince > 20_000) {
                    val flags = kit.onMain {
                        val g = app!!.phone.games
                        "games.isAppActive=${g.isAppActive} · yut.isWindowVisible=${yut().isWindowVisible} · " +
                            "yut.isWindowOccluded=${yut().isWindowOccluded} · yut.screen=${yut().screen}"
                    }
                    kit.shot("4-bot-stalled")
                    kit.report("bot-stalled", "컴퓨터 차례 20초 판 그대로 · $flags")
                    throw AssertionError("컴퓨터 차례가 20초 동안 안 둔다 — $flags · ${look()}")
                }
                stuckSince = null
            } else {
                stuckSince = null
            }
            if (SystemClock.uptimeMillis() > nextShot && shots < 6) {
                shots += 1
                kit.shot("4-play-$shots")
                nextShot = SystemClock.uptimeMillis() + 20_000
            }
            Thread.sleep(100)
        }
        val done = look()
        Thread.sleep(1_000)
        kit.waitTag(YutTags.RESULT, 10_000)
        kit.shot("5-result")
        kit.report(
            "practice",
            "연습판 끝 ${done.finished} · 이긴 편 ${done.winner}(나 ${done.mySide}) · 던짐 $throws · 판 위 말 $boardTaps · 기다리는 말 $enterTaps · " +
                "도착 고리 $ringTaps · 두 번 누름 $secondTaps · 결과 칩 $chipTaps · 컴퓨터 차례 $botTurns · ${(SystemClock.uptimeMillis() - begin) / 1000}초",
        )
        assertTrue("300초 안에 연습판이 안 끝났다", done.finished)
        assertTrue("손가락 조작이 너무 적다: 던짐 $throws · 말 ${boardTaps + enterTaps}", throws >= 5 && boardTaps + enterTaps >= 5)
        assertTrue("기다리는 말 · 판 위 말을 둘 다 눌러 보지 못했다: $enterTaps · $boardTaps", enterTaps >= 1 && boardTaps >= 1)
        assertTrue("도착 고리 · 두 번 누르기를 둘 다 써 보지 못했다: $ringTaps · $secondTaps", ringTaps >= 1 && secondTaps >= 1)
        assertTrue("컴퓨터가 한 번도 두지 않았다", botTurns >= 1)

        // [다시 하기] → 새 연습판, [나가기] → 로비.
        scrollIntoView(YutTags.AGAIN)
        kit.tapTag(YutTags.AGAIN)
        assertTrue("[다시 하기]를 눌렀는데 새 판이 아니다", kit.waitFor(5_000) { kit.onMain { yut().practice?.game?.winnerSide == null && yut().practice != null } })
        Thread.sleep(1_000)
        kit.shot("6-again")
        scrollIntoView(YutTags.LEAVE_MATCH)
        kit.tapTag(YutTags.LEAVE_MATCH)
        assertTrue("[나가기]를 눌렀는데 로비가 아니다", kit.waitFor(5_000) { look().screen == YutScreen.lobby })
        Thread.sleep(800)
        kit.shot("7-lobby")
        kit.report("again-leave", "결과 [다시 하기] 손가락 → 새 연습판 · [나가기] 손가락 → 로비")
        assertEquals(YutScreen.lobby, look().screen)
    }

    private companion object {
        const val SWIPE = 5
    }
}
