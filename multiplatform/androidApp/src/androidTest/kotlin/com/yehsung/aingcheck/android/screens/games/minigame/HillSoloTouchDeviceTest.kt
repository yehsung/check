// 원본 없음 — 〔12-22 · 대표 상시 규칙 #r_xUCeHcKLSfgO〕 언덕 묘기 코스 **혼자 판**을 사람처럼 손가락으로 한 판 끝까지 — 창 없는 에뮬레이터 · 시스템 터치.
// 조립 셸(진짜 라우트 · 허브 · GamesMiniGameScreen)을 기기 스텁 서버(망 0)로 띄워 로그인(손가락 + 키 이벤트) → 딥링크 games/hill →
//  ① 시작 카드(캔버스) 누름 → 출발  ② 가속 페달 쥠 2초 → 차가 간다(엔진 gasHeld)  ③ 가속 떼고 브레이크 쥠 → 엔진 brakeHeld · 두 페달 함께 · 하나만 떼기
//  ④ 남은 판: 가속 쥠 · 4초마다 브레이크 0.3초 — 넘어지거나 끝날 때까지  ⑤ 결과 카드: 페달은 꺼짐 · 밟아도 판 그대로  ⑥ 결과 카드 누름([다시]) → 가속 → 새 판 출발.
// 엔진(HillGame)은 '눈'으로만 읽는다. 결과 줄 · 사진은 evidence/hill-touch/. 영상은 호스트 screenrecord.
package com.yehsung.aingcheck.android.screens.games.minigame

import android.os.SystemClock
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
import com.yehsung.aingcheck.core.rules.minigame.hill.HillGame
import com.yehsung.aingcheck.core.rules.minigame.hill.HillStunt
import com.yehsung.aingcheck.core.rules.minigame.hill.HillStuntPiece
import com.yehsung.aingcheck.core.rules.minigame.hill.HillStuntText
import com.yehsung.aingcheck.core.stores.games.GamesPlayController
import com.yehsung.aingcheck.ui.games.minigame.MiniGameScreenTags
import com.yehsung.aingcheck.ui.games.minigame.hill.HillPedalTags
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import kotlin.math.abs

@RunWith(AndroidJUnit4::class)
class HillSoloTouchDeviceTest {
    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()
    private var scenario: ActivityScenario<ComponentActivity>? = null
    private var app: AssembledStubApp? = null
    @Volatile private var activity: ComponentActivity? = null
    private val kit by lazy { SystemTouchKit(instrumentation, { activity }, "hill-touch") }
    private var tokens = 0

    @After
    fun tearDown() {
        kit.fingers.liftAll()
        Thread.sleep(1_500)
        instrumentation.runOnMainSync { app?.close() }
        scenario?.close()
    }

    /** 미니게임 스텁: 토큰 · 제출 · 오늘 순위(지어낸 이름) · 공개(HillEvidenceDeviceTest 와 같다). */
    private fun routes(call: StubCall): Pair<Int, String>? = when (call.rpc) {
        "minigame_start_round" -> 200 to """{"status":"ok","token":"t${++tokens}"}"""
        "minigame_submit_score" -> 200 to """{"status":"ok","best_score":${call.field("p_score") ?: "0"},"plays":1,"improved":true}"""
        "minigame_board" -> 200 to """[{"user_id":"u-evidence-1","display_name":"지윤","best_score":2871},""" +
            """{"user_id":"u-evidence-2","display_name":"민서","best_score":2410},{"user_id":"u-evidence-3","display_name":"하준","best_score":1560}]"""
        "minigame_yesterday_winner" -> 200 to "[]"
        else -> if (call.path == "/rest/v1/profiles" && call.method == "GET") 200 to """[{"minigame_public":true}]""" else null
    }

    private data class Look(
        val phase: HillGame.Phase, val gas: Boolean, val brake: Boolean, val meters: Int, val cx: Double, val originX: Double,
        val tick: Long, val roundSerial: Long, val gameOverSerial: Long, val endReason: String?,
    )

    private lateinit var controller: () -> GamesPlayController

    private fun look(): Look = kit.onMain {
        val c = controller()
        val g = c.hill
        Look(
            g.phase, g.gasHeld, g.brakeHeld, g.distanceMeters.toInt(), g.car.cx.toDouble(), g.car.originX.toDouble(), g.tick.toLong(),
            c.roundSerial.toLong(), c.gameOverSerial.toLong(), g.endReason?.toString(),
        )
    }

    @Test
    fun aWholeSoloRunWithSystemTouchesThenRetry() {
        val a = AssembledStubApp(instrumentation.targetContext.filesDir, duelsEnabled = false, extra = ::routes)
        app = a
        scenario = ShellTouchLauncher.launch(a, dark = false) { activity = it }
        ShellTouchLauncher.signInByTouch(kit)

        // 딥링크 games/hill → 라우트 → 허브 → 언덕 화면(페달 줄).
        a.requests.trySend(RouteRequest(AingRoute.MiniGame(AingMiniGame.HILL), accept = false))
        kit.waitTag(HillPedalTags.GAS)
        kit.waitTag(MiniGameScreenTags.CANVAS)
        val hub = a.phone.games.miniGames
        assertTrue("판 토큰을 못 받았다", kit.waitFor(20_000) { kit.onMain { hub.roundToken != null } })
        Thread.sleep(1_500)
        controller = { requireNotNull(hub.controller) }
        assertEquals(MiniGameKind.hill, kit.onMain { controller().kind })
        val ready = look()
        assertEquals("시작 전 화면이 아니다", HillGame.Phase.Ready, ready.phase)
        kit.shot("1-start")
        kit.report("enter", "딥링크 games/hill → 언덕 혼자 시작 카드 · 판 번호 ${ready.roundSerial}")

        val gas = kit.center(HillPedalTags.GAS)
        val brake = kit.center(HillPedalTags.BRAKE)
        val canvas = kit.center(MiniGameScreenTags.CANVAS)

        // ① 시작 카드(캔버스) 누름 → 출발.
        kit.tap(canvas)
        assertTrue("시작 카드를 눌렀는데 출발하지 않았다: ${look()}", kit.waitFor(3_000) { look().phase == HillGame.Phase.Running })
        val started = look()
        kit.report("start-tap", "시작 카드 손가락 → 판 ${started.phase} · 판 번호 ${ready.roundSerial} → ${started.roundSerial}")

        // ② 가속 쥠 2초.
        kit.fingers.press(GAS, gas)
        Thread.sleep(2_000)
        val afterGas = look()
        kit.shot("2-gas")
        kit.report("gas", "가속 쥠 2초 → 엔진 가속 ${afterGas.gas} · ${started.meters} m → ${afterGas.meters} m · 차 x ${started.cx.toInt()} → ${afterGas.cx.toInt()}")
        assertTrue("밟은 가속이 엔진에 안 들어갔다", afterGas.gas)
        assertTrue("가속을 2초 밟았는데 차가 앞으로 안 갔다: ${started.cx} → ${afterGas.cx}", afterGas.cx > started.cx)

        // ③ 가속 떼고 브레이크 쥠 → 브레이크만 · 두 페달 함께 · 브레이크만 떼기 · 다 떼기.
        kit.fingers.lift(GAS)
        kit.fingers.press(BRAKE, brake)
        Thread.sleep(500)
        val braking = look()
        kit.fingers.press(GAS, gas)
        Thread.sleep(400)
        val both = look()
        kit.fingers.lift(BRAKE)
        Thread.sleep(300)
        val gasOnly = look()
        kit.report(
            "brake",
            "브레이크 쥠 → 엔진 브레이크 ${braking.brake} · 가속 ${braking.gas} | 두 페달 → ${both.gas}/${both.brake} | 브레이크만 뗌 → ${gasOnly.gas}/${gasOnly.brake}",
        )
        assertTrue("브레이크 누름이 엔진에 안 들어갔다", braking.phase != HillGame.Phase.Running || (braking.brake && !braking.gas))
        assertTrue("두 페달을 함께 밟았는데 엔진엔 하나만 있다", both.phase != HillGame.Phase.Running || (both.gas && both.brake))
        assertTrue("브레이크만 뗐는데 가속도 풀렸다", gasOnly.phase != HillGame.Phase.Running || (gasOnly.gas && !gasOnly.brake))

        // ④ 남은 판: 가속 쥠 · 4초마다 브레이크 0.3초.
        val begin = SystemClock.uptimeMillis()
        var brakes = 1
        var lastBrake = begin
        var shots = 0
        var nextShot = begin + 6_000
        while (SystemClock.uptimeMillis() - begin < 150_000) {
            val l = look()
            if (l.phase == HillGame.Phase.Result) break
            val now = SystemClock.uptimeMillis()
            if (l.phase == HillGame.Phase.Running && !kit.fingers.isDown(GAS)) kit.fingers.press(GAS, gas)
            if (l.phase == HillGame.Phase.Running && now - lastBrake > 4_000) {
                kit.fingers.lift(GAS)
                kit.fingers.press(BRAKE, brake)
                Thread.sleep(300)
                kit.fingers.lift(BRAKE)
                brakes += 1
                lastBrake = SystemClock.uptimeMillis()
            }
            if (now > nextShot && shots < 4) {
                shots += 1
                kit.shot("3-run-$shots")
                nextShot = now + 6_000
            }
            Thread.sleep(50)
        }
        kit.fingers.liftAll()
        val end = look()
        Thread.sleep(800)
        kit.shot("4-result")
        kit.report("run", "한 판 끝 → ${end.phase} · ${end.meters} m · 끝 까닭 ${end.endReason} · 브레이크 $brakes 번 · 판 끝 신호 ${end.gameOverSerial} · ${(SystemClock.uptimeMillis() - begin) / 1000}초")
        assertEquals("150초 안에 판이 안 끝났다(거리 ${end.meters} m)", HillGame.Phase.Result, end.phase)
        assertTrue("손가락으로 간 거리가 너무 짧다: ${end.meters} m", end.meters >= 20)
        assertTrue("판 끝 신호가 없다", end.gameOverSerial >= 1)

        // ⑤ 결과: 페달은 꺼짐 · 밟아도 판 그대로.
        assertTrue("결과 화면인데 가속 페달이 살아 있다", kit.nodeOrNull(HillPedalTags.GAS)?.disabled == true)
        kit.fingers.press(GAS, gas)
        Thread.sleep(300)
        kit.fingers.lift(GAS)
        assertEquals("결과 화면의 페달이 판을 바꿨다", HillGame.Phase.Result, look().phase)

        // ⑥ 결과 카드 누름([다시]) → 시작 전 → 가속 → 새 판.
        Thread.sleep(1_200)
        kit.tap(canvas)
        assertTrue("결과 카드를 눌렀는데 [다시]가 안 됐다: ${look().phase}", kit.waitFor(3_000) { look().phase == HillGame.Phase.Ready })
        val serial1 = look().roundSerial
        kit.fingers.press(GAS, gas)
        val again = kit.waitFor(3_000) { look().phase == HillGame.Phase.Running }
        Thread.sleep(1_500)
        val l2 = look()
        kit.shot("5-retry")
        kit.fingers.lift(GAS)
        kit.report("retry", "결과 카드 손가락 → [다시] → 가속 → 새 판 ${l2.phase} · 판 번호 $serial1 → ${l2.roundSerial} · 차 x ${l2.originX.toInt()} → ${l2.cx.toInt()}")
        assertTrue("다시 판에서 가속을 밟았는데 출발하지 않았다", again)
        assertTrue("다시 판의 판 번호가 안 올랐다", l2.roundSerial > serial1)
        assertTrue("다시 판에서 차가 안 간다", l2.cx > l2.originX)
        assertTrue("다 뗐는데 엔진에 가속이 남았다", kit.waitFor(1_000) { !look().gas })
    }

    /** 화면 모드(영상): `-e dark true` 면 어두운 모드. */
    private val dark get() = InstrumentationRegistry.getArguments().getString("dark") == "true"

    /** 이 판에서 바퀴가 닿은 채(고리 밖) 45° 넘게 기운 자리(m · 도)와, 그 뒤 바퀴로 다시 서서 5 m 를 더 갔을 때의 기운 각. */
    private var tilt: Pair<Int, Int>? = null
    private var stood: Int? = null

    /** [ms] 동안 20 ms 마다 차를 보며 기울었다 다시 섰는지 적는다. */
    private fun watch(ms: Long) {
        val until = SystemClock.uptimeMillis() + ms
        do {
            kit.onMain {
                val g = controller().hill
                val car = g.car
                val deg = ((((car.a * 360) shr 24) % 360 + 540) % 360 - 180).toInt()
                val m = g.distanceMeters.toInt()
                if (g.phase == HillGame.Phase.Running && g.stunt?.loop == null && !car.airborne && car.contacts > 0) {
                    val t = tilt
                    if (abs(deg) > 45) {
                        tilt = m to deg
                    } else if (t != null && abs(deg) < 30 && m >= t.first + 5) {
                        stood = t.second
                        tilt = null
                    }
                }
            }
            Thread.sleep(20)
        } while (SystemClock.uptimeMillis() < until)
    }

    /**
     * 〔12-25 · 대표 #d_SirxW9zVBNVU〕 머리가 땅에 닿을 때만 끝난다 — 사람처럼 여러 판(최대 8), 가속을 톡톡 끊어 밟아 다섯을 다 볼 때까지 둔다.
     * ① 첫 골짜기를 넘어 내린 뒤 이어 달림 ② 공중 브레이크의 누름 · 뗌 ③ 바퀴가 닿은 채 45° 넘게 기울었다가 다시 서서 5 m 더 감
     * ④ 가속을 쥐고 있다 머리가 닿아 끝남('머리가 닿았어요') ⑤ 마지막 판: 가속 1초 뒤 손을 놓고 30초 — 커피가 떨어져 끝남('커피가 떨어졌어요').
     * '가속 0.4초 · 뗌 1.5초' 는 엔진에 늦음을 흔들어 넣어 고른 손이다(③이 두세 판에 한 번쯤 나온다 · head-1225/tilt.js).
     */
    @Test
    fun onlyTheHeadOrTheCoffeeEndsTheRun() {
        val a = AssembledStubApp(instrumentation.targetContext.filesDir, duelsEnabled = false, extra = ::routes)
        app = a
        scenario = ShellTouchLauncher.launch(a, dark = dark) { activity = it }
        ShellTouchLauncher.signInByTouch(kit)
        a.requests.trySend(RouteRequest(AingRoute.MiniGame(AingMiniGame.HILL), accept = false))
        kit.waitTag(HillPedalTags.GAS)
        kit.waitTag(MiniGameScreenTags.CANVAS)
        val hub = a.phone.games.miniGames
        assertTrue("판 토큰을 못 받았다", kit.waitFor(20_000) { kit.onMain { hub.roundToken != null } })
        Thread.sleep(1_500)
        controller = { requireNotNull(hub.controller) }
        val gas = kit.center(HillPedalTags.GAS)
        val brake = kit.center(HillPedalTags.BRAKE)
        val canvas = kit.center(MiniGameScreenTags.CANVAS)
        fun running() = look().phase == HillGame.Phase.Running
        fun bubble() = kit.onMain { HillStuntText.endBubble(controller().hill) }
        fun again() {
            Thread.sleep(1_500)
            kit.tap(canvas)
            assertTrue("[다시]가 안 됐다", kit.waitFor(3_000) { look().phase == HillGame.Phase.Ready })
        }
        val landing = kit.onMain {
            val kicker = controller().hill.terrain.stunt!!.zones.first { it.piece == HillStuntPiece.kicker }
            HillStunt.floorDivInt(kicker.landN - HillStunt.X0N, 2)
        }

        var crossed = false
        var airBraked = false
        var head: String? = null
        var round = 0
        while (round < 8 && !(crossed && airBraked && stood != null && head != null)) {
            if (round > 0) again()
            round += 1
            tilt = null
            kit.tap(canvas)
            assertTrue("출발하지 않았다", kit.waitFor(3_000) { running() })
            var taps = 0
            while (running() && taps < 45 && !(crossed && airBraked && stood != null)) {
                taps += 1
                kit.fingers.press(GAS, gas)
                watch(400)
                kit.fingers.lift(GAS)
                if (!airBraked && kit.waitFor(600) { kit.onMain { controller().hill.car.airborne } }) {
                    kit.fingers.press(BRAKE, brake)
                    val held = kit.waitFor(400) { kit.onMain { controller().hill.let { it.brakeHeld && it.car.airborne } } }
                    watch(250)
                    kit.fingers.lift(BRAKE)
                    airBraked = held && kit.waitFor(400) { !look().brake }
                }
                watch(1_500)
                val l = look()
                if (!crossed && l.phase == HillGame.Phase.Running && l.meters >= landing + 3) {
                    crossed = true
                    kit.shot("6-crossed")
                }
            }
            kit.report("round-$round", "끊어 밟기 $taps 번 · ${look().meters} m · 골짜기(받이 $landing m) $crossed · 공중 브레이크 $airBraked · 다시 선 각 $stood")
            if (running()) kit.fingers.press(GAS, gas)
            assertTrue("가속을 쥐고 120초 동안 안 끝났다", kit.waitFor(120_000) { !running() })
            val said = bubble()
            kit.shot("7-end-$round")
            val end = look()
            kit.fingers.liftAll()
            kit.report("end-$round", "끝 ${end.endReason} · ${end.meters} m · 글 '$said'")
            if (end.endReason == "crashed") {
                assertTrue("머리가 안 닿았는데 넘어져 끝났다", kit.onMain { controller().hill.car.crashed })
                head = said ?: head
            }
            assertTrue("결과가 안 섰다", kit.waitFor(5_000) { look().phase == HillGame.Phase.Result })
        }
        assertTrue("첫 골짜기를 넘어 달리는 것을 못 봤다", crossed)
        assertTrue("공중에서 브레이크를 쥐었다 떼는 것을 못 봤다", airBraked)
        assertTrue("45° 넘게 기울었다가 다시 서서 달리는 것을 못 봤다", stood != null)
        assertEquals("머리 닿음과 그 글을 못 봤다", "머리가 닿았어요", head)

        // ⑤ 가속 1초 → 손을 놓는다. 커피 30초가 다 떨어진 뒤에야 끝나고 간 거리가 남는다.
        again()
        kit.fingers.press(GAS, gas)
        Thread.sleep(1_000)
        kit.fingers.lift(GAS)
        assertTrue("가속을 밟았는데 출발하지 않았다", running())
        assertTrue("손을 놓고 60초 동안 안 끝났다", kit.waitFor(60_000) { !running() })
        val coffee = bubble()
        kit.shot("8-coffee")
        val l = look()
        kit.report("coffee", "손 놓고 → ${l.endReason} · 걸음 ${l.tick} · ${l.meters} m · 글 '$coffee'")
        assertEquals("커피가 떨어져 끝나야 한다", "outOfCoffee", l.endReason)
        assertEquals("커피가 떨어졌어요", coffee)
        assertTrue("커피가 남았는데 끝났거나 간 거리가 안 남았다(걸음 ${l.tick} · ${l.meters} m)", l.tick >= 3_600 && l.meters > 0)
    }

    private companion object {
        const val GAS = 0
        const val BRAKE = 1
    }
}
