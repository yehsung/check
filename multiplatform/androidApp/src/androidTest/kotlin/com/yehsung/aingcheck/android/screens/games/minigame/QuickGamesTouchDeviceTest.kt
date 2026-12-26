// 원본 없음 — 〔12-25 · 대표 상시 규칙 #r_xUCeHcKLSfgO〕 플래피 · 타이밍 바를 **손가락으로 한 판 끝까지**(창 없는 에뮬레이터) · 장 간격과 누름→움직임 재기.
//
// 손가락은 시스템 입력 길(SystemTouchKit — UiAutomation.injectInputEvent)이다. 시험은 판을 읽기만 하고, 움직이는 것은 손가락뿐이다.
// 재는 값은 고치기 전 코드에서도 같은 파일로 잰다(고친 뒤에 생긴 이름을 부르지 않는다). 에뮬레이터 값은 진짜 폰과 다르다 — 전후 견주기에만 쓴다.
package com.yehsung.aingcheck.android.screens.games.minigame

import android.os.Handler
import android.os.HandlerThread
import android.os.SystemClock
import android.view.FrameMetrics
import android.view.MotionEvent
import android.view.Window
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.withFrameNanos
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.android.app.AssembledStubApp
import com.yehsung.aingcheck.android.screens.games.SystemTouchKit
import com.yehsung.aingcheck.core.rules.minigame.FlappyGame
import com.yehsung.aingcheck.core.rules.minigame.TimingBarGame
import com.yehsung.aingcheck.core.stores.games.GamesPlayController
import com.yehsung.aingcheck.ui.games.minigame.MiniGameScreenTags
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.isActive
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.util.concurrent.ConcurrentLinkedQueue
import kotlin.math.abs

@RunWith(AndroidJUnit4::class)
class QuickGamesTouchDeviceTest {
    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()
    /** 화면 모드(영상): `-e dark true` 면 어두운 모드. */
    private val dark get() = InstrumentationRegistry.getArguments().getString("dark") == "true"
    private var app: AssembledStubApp? = null
    private var activity: ComponentActivity? = null
    private val metrics = ConcurrentLinkedQueue<LongArray>()
    private val vsyncs = ConcurrentLinkedQueue<Long>()

    /** 장마다 메인이 놓아 두는 판의 사본(시험 스레드가 앞을 본다). */
    @Volatile private var flappy: FlappyGame? = null
    @Volatile private var timing: TimingBarGame? = null
    @Volatile private var heardAt = 0L
    private var heardCount = 0

    /** 닿음마다 [손가락을 만든 때 → 창에 온 때, 창에 온 때 → 판이 들은 때(그 자리에서 안 들었으면 −1)] ms. 앞의 것은 시험 도구 · 시스템 몫, 뒤의 것이 앱 몫이다. */
    private val arrivals = ConcurrentLinkedQueue<DoubleArray>()

    private inner class Watch(private val inner: Window.Callback, private val count: () -> Int) : Window.Callback by inner {
        override fun dispatchTouchEvent(event: MotionEvent): Boolean {
            val down = event.actionMasked == MotionEvent.ACTION_DOWN || event.actionMasked == MotionEvent.ACTION_POINTER_DOWN
            val came = SystemClock.uptimeMillis()
            val before = count()
            val t = System.nanoTime()
            val used = inner.dispatchTouchEvent(event)
            if (down) arrivals += doubleArrayOf((came - event.eventTime).toDouble(), if (count() != before) (System.nanoTime() - t) / 1e6 else -1.0)
            return used
        }
    }

    @After
    fun tearDown() = instrumentation.runOnMainSync { app?.close() }

    private fun open(route: String, name: String, body: (SystemTouchKit, GamesPlayController) -> Unit) {
        val kit = SystemTouchKit(instrumentation, { activity }, name)
        val thread = HandlerThread("frame-metrics").apply { start() }
        val listener = Window.OnFrameMetricsAvailableListener { _, m, _ ->
            metrics += longArrayOf(
                m.getMetric(FrameMetrics.INTENDED_VSYNC_TIMESTAMP), m.getMetric(FrameMetrics.TOTAL_DURATION),
                m.getMetric(FrameMetrics.INPUT_HANDLING_DURATION) + m.getMetric(FrameMetrics.ANIMATION_DURATION) +
                    m.getMetric(FrameMetrics.LAYOUT_MEASURE_DURATION) + m.getMetric(FrameMetrics.DRAW_DURATION),
                m.getMetric(FrameMetrics.SYNC_DURATION) + m.getMetric(FrameMetrics.COMMAND_ISSUE_DURATION) + m.getMetric(FrameMetrics.SWAP_BUFFERS_DURATION),
            )
        }
        ActivityScenario.launch(ComponentActivity::class.java).use { scenario ->
            lateinit var controller: GamesPlayController
            scenario.onActivity { act ->
                activity = act
                val a = AssembledStubApp(instrumentation.targetContext.filesDir, duelsEnabled = false)
                app = a
                act.window.addOnFrameMetricsAvailableListener(listener, Handler(thread.looper))
                act.setContent {
                    AingTheme(dark = dark) { MiniGameRoute(a.phone.games, route, null, onBack = {}) }
                    LaunchedEffect(Unit) {
                        while (isActive) withFrameNanos { nanos ->
                            vsyncs += nanos
                            val c = a.phone.games.miniGames.controller ?: return@withFrameNanos
                            flappy = c.flappy.copy()
                            timing = c.timing.copy()
                            val count = c.flappy.flapCount + c.timing.roundScores.size
                            if (count != heardCount) {
                                heardCount = count
                                heardAt = SystemClock.uptimeMillis()
                            }
                        }
                    }
                }
            }
            kit.waitTag(MiniGameScreenTags.CANVAS)
            Thread.sleep(800)
            scenario.onActivity { act ->
                controller = requireNotNull(app!!.phone.games.miniGames.controller)
                act.window.callback = Watch(act.window.callback) { controller.flappy.flapCount + controller.timing.roundScores.size }
            }
            body(kit, controller)
            kit.fingers.liftAll()
        }
        thread.quitSafely()
    }

    /** 한 줄: 장 간격(가운데 · 늦은 쪽 5% · 1% · 두 배로 늘어진 비율)과 한 장의 일(메인 · 그리기 스레드 · 전체, ms). */
    private fun measure(kit: SystemTouchKit, label: String, taps: List<Long>) {
        fun pick(values: List<Double>, q: Double) = if (values.isEmpty()) 0.0 else values.sorted()[((values.size - 1) * q).toInt()]
        fun three(values: List<Double>) = listOf(0.5, 0.95, 0.99).joinToString("/") { "%.1f".format(pick(values, it)) }
        val gaps = vsyncs.toList().distinct().zipWithNext { a, b -> (b - a) / 1e6 }
        val base = pick(gaps, 0.5)
        val m = metrics.toList()
        kit.report(
            label,
            "장 ${gaps.size} 간격 p50/95/99=${three(gaps)}ms 두배=${"%.1f".format(100.0 * gaps.count { it > base * 1.5 } / maxOf(1, gaps.size))}% " +
                "메인=${three(m.map { it[2] / 1e6 })} 그리기=${three(m.map { it[3] / 1e6 })} 전체=${three(m.map { it[1] / 1e6 })} " +
                "누름→움직임=${three(taps.map { it.toDouble() })}ms(${taps.size}번)",
        )
        val came = arrivals.toList()
        val heard = came.map { it[1] }.filter { it >= 0 }
        kit.report(label, "도구 → 창=${three(came.map { it[0] })}ms · 창 → 판(그 자리에서 들음 ${heard.size}/${came.size})=${"%.2f/%.2f/%.2f".format(pick(heard, 0.5), pick(heard, 0.95), pick(heard, 0.99))}ms")
        arrivals.clear()
        metrics.clear()
        vsyncs.clear()
    }

    /** 다음 누름을 번갈아 두 엄지로 — 앞 엄지는 다음 엄지가 닿은 뒤에 뗀다. 돌려주는 값: 닿음 → 판이 움직인 때(ms), 안 들렸으면 null. */
    private inner class Thumbs(private val kit: SystemTouchKit) {
        private val b = kit.bounds(MiniGameScreenTags.CANVAS)
        private val at = listOf(b.left + b.width * 0.25f to b.top + b.height * 0.6f, b.right - b.width * 0.25f to b.top + b.height * 0.6f)
        private var next = 0
        fun press(overlap: Boolean): Long? {
            val before = heardAt
            val now = SystemClock.uptimeMillis()
            if (!overlap) kit.fingers.liftAll()
            kit.fingers.press(next, at[next])
            kit.fingers.lift(1 - next)
            next = 1 - next
            val until = now + 120
            while (heardAt == before && SystemClock.uptimeMillis() < until) Thread.sleep(1)
            return if (heardAt == before) null else heardAt - now
        }
    }

    private fun target(g: FlappyGame): Double =
        g.pipes.firstOrNull { it.x + FlappyGame.pipeWidth >= g.hitbox.x - 1 }?.center(g.elapsed) ?: (FlappyGame.height / 2)

    /** 지금 뛰는 쪽이 0.7초를 더 잘 사는가. */
    private fun wantsFlap(g: FlappyGame): Boolean {
        fun run(flapFirst: Boolean): Pair<Int, Double> {
            val p = g.copy()
            if (flapFirst) p.flap()
            for (k in 0 until 42) {
                if (k > 4 && p.bird.y > target(p) + 10 && p.bird.vy > 0) p.flap()
                p.step(1.0 / 60)
                if (p.phase != FlappyGame.Phase.Running) return k to Double.MAX_VALUE
            }
            return 42 to abs(p.bird.y - target(p))
        }
        val yes = run(true)
        val no = run(false)
        if (yes.first != no.first) return yes.first > no.first
        return g.bird.y > target(g) + 10 && g.bird.vy > 0
    }

    /** 플래피: 17점(기둥이 움직이는 구간)을 넘길 때까지 다시 둔다. */
    @Test
    fun flappyFullRoundsWithRealFingers() = open("flappy", "quick-flappy") { kit, _ ->
        val taps = mutableListOf<Long>()
        var best = 0
        var lost = 0
        for (round in 1..8) {
            val thumbs = Thumbs(kit)
            thumbs.press(overlap = false)
            val until = SystemClock.uptimeMillis() + 90_000
            var seen: FlappyGame? = null
            while (SystemClock.uptimeMillis() < until) {
                val g = flappy
                if (g == null || g === seen) { Thread.sleep(1); continue }
                seen = g
                if (g.phase == FlappyGame.Phase.Result) break
                if (g.phase == FlappyGame.Phase.Running && wantsFlap(g)) thumbs.press(overlap = false)?.let { taps += it } ?: run { lost += 1 }
            }
            kit.fingers.liftAll()
            val score = seen?.score ?: 0
            best = maxOf(best, score)
            kit.report("플래피", "판 $round 점수 $score")
            kit.shot("round-$round")
            Thread.sleep(900)
            if (best >= 25) break
        }
        measure(kit, "플래피 재기", taps)
        kit.report("플래피", "최고 $best · 안 들린 누름 $lost")
        assertTrue("움직이는 기둥 구간(17점)을 못 넘겼다(최고 $best)", best > 17)
    }

    /** 앞 엄지를 떼기 전에 다음 엄지가 닿는다(0.16초마다 열 번 · 0.08초 겹침). 열 번 다 들려야 한다. */
    @Test
    fun overlappingThumbsAreAllHeard() = open("flappy", "quick-thumbs") { kit, c ->
        val b = kit.bounds(MiniGameScreenTags.CANVAS)
        val at = listOf(b.left + b.width * 0.25f to b.top + b.height * 0.6f, b.right - b.width * 0.25f to b.top + b.height * 0.6f)
        kit.tap(at[0])
        Thread.sleep(200)
        val before = kit.onMain { c.flappy.flapCount }
        for (i in 0 until 10) {
            kit.fingers.press(i % 2, at[i % 2])
            Thread.sleep(80)
            kit.fingers.lift(1 - i % 2)
            Thread.sleep(80)
        }
        kit.fingers.liftAll()
        val heard = kit.onMain { c.flappy.flapCount } - before
        kit.report("두 엄지", "열 번 중 $heard 번 들림")
        assertEquals("겹친 누름이 사라졌다", 10, heard)
    }

    /** 타이밍 바: 열 라운드 끝까지. 마커가 과녁을 지날 때 누른다. */
    @Test
    fun timingBarFullRoundsWithRealFingers() = open("timing", "quick-timing") { kit, c ->
        for (round in 1..2) {
            val thumbs = Thumbs(kit)
            val taps = mutableListOf<Long>()
            thumbs.press(overlap = false)
            val until = SystemClock.uptimeMillis() + 60_000
            var seen: TimingBarGame? = null
            while (SystemClock.uptimeMillis() < until) {
                val g = timing
                if (g == null || g === seen) { Thread.sleep(1); continue }
                seen = g
                val p = g.phase
                if (p is TimingBarGame.Phase.Finished) break
                if (p !is TimingBarGame.Phase.Running) continue
                val period = TimingBarGame.period(p.round)
                val a = TimingBarGame.markerPosition(p.t, period) - g.target.first
                val next = TimingBarGame.markerPosition(p.t + 1.0 / 60, period) - g.target.first
                if (a * next <= 0) thumbs.press(overlap = false)?.let { taps += it }
            }
            kit.report("타이밍 바", "판 $round 총점 ${kit.onMain { c.timing.total }} 라운드 ${kit.onMain { c.timing.roundScores.toList() }}")
            kit.shot("round-$round")
            assertEquals("열 라운드를 다 못 뒀다", 10, kit.onMain { c.timing.roundScores.size })
            measure(kit, "타이밍 바 재기", taps)
            kit.fingers.liftAll()
            Thread.sleep(1_200)
        }
    }

    /** 정지 단추 · 정지 카드 · 3-2-1 중의 누름은 판으로 안 새고, 이어한 뒤 쥐고 있으면 한 번만 들린다. */
    @Test
    fun pausePressesNeverReachTheBoard() = open("timing", "quick-pause") { kit, c ->
        fun heard(): Int { Thread.sleep(300); return kit.onMain { c.timing.roundScores.size } }
        val b = kit.bounds(MiniGameScreenTags.CANVAS)
        val center = b.left + b.width * 0.5f to b.top + b.height * 0.7f
        val corner = b.left + b.width * 0.06f to b.bottom - b.height * 0.06f
        kit.tap(center)
        kit.tapTag(MiniGameScreenTags.PAUSE)
        kit.waitTag(MiniGameScreenTags.RESUME)
        assertEquals("정지 단추 누름이 판으로 샜다", 0, heard())
        kit.shot("paused")
        kit.tap(corner)
        assertEquals("정지 카드 위 누름이 판으로 샜다", 0, heard())
        kit.tapTag(MiniGameScreenTags.RESUME)
        kit.tap(corner)
        assertEquals("3-2-1 중 누름이 판으로 샜다", 0, heard())
        assertTrue("이어하기가 안 끝났다", kit.waitFor(6_000) { kit.onMain { !c.isFrozen } })
        kit.fingers.press(0, center)
        Thread.sleep(1_600)
        kit.fingers.lift(0)
        assertEquals("이어한 뒤 누름이 안 들렸거나, 쥐고 있는데 두 번 들렸다", 1, heard())
        kit.tap(center)
        assertEquals(2, heard())
        kit.report("정지", "정지 단추 · 카드 · 3-2-1 누름 0번 샘 · 1.6초 쥐기 1번")
    }
}
