// 원본 없음 — 〔12-22 · 대표 상시 규칙 #r_xUCeHcKLSfgO〕 '손가락으로 한 판' 기기 시험 공용 틀(창 없는 에뮬레이터 · 시험 APK 전용).
// - 손가락: UiAutomation.injectInputEvent(터치스크린 MotionEvent) — `adb shell input` 과 같은 시스템 입력 길. 여러 손가락(ACTION_POINTER_DOWN/UP)을 넣는다.
//   글자: Instrumentation.sendStringSync(키 이벤트 — 시스템 입력 길).
// - 자리: 화면의 의미 나무(ViewRootForTest.semanticsOwner)에서 꼬리표를 찾아 boundsInWindow + decorView 화면 자리 → 화면 픽셀.
//   Compose 시험 틀(createAndroidComposeRule)을 쓰지 않는다 — 그 틀은 프레임 시계를 시험이 쥐어 판이 실제 시간으로 안 돈다(영상이 멈춘다).
// - 기록: 결과 줄(로그캣 AINGCHECK-TOUCH · evidence/<폴더>/<이름>-results.txt) · 화면 사진(uiAutomation.takeScreenshot).
// 본보기: games/santa-boss-and-1221 c9f5f4b66 SantaBossTouchDeviceTest(한 손가락 · 웹뷰). 쓰는 법: .claude/xmas-game-1221/android/TOUCH-PLAY-HARNESS.md.
package com.yehsung.aingcheck.android.screens.games

import android.app.Activity
import android.app.Instrumentation
import android.graphics.Bitmap
import android.os.Build
import android.os.SystemClock
import android.util.Log
import android.view.InputDevice
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.view.inspector.WindowInspector
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.platform.ViewRootForTest
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import org.junit.Assert.assertTrue
import java.io.File

class SystemTouchKit(
    private val instrumentation: Instrumentation,
    /** 지금 앞에 있는 Activity(시험 Activity 가 다시 만들어지면 새것). */
    private val activity: () -> Activity?,
    /** evidence/ 아래 폴더 이름 · 결과 파일 · 사진 앞머리. */
    private val name: String,
) {
    // ------------------------------------------------------------------ 손가락

    val fingers = Fingers()

    inner class Fingers {
        private val down = sortedMapOf<Int, Pair<Float, Float>>()
        private var downTime = 0L
        private var staleCleared = false

        /** 마지막으로 다 뗀 접촉이 눌려 있던 시간(ms) — 앱이 받는 터치 시각 그대로. 맥이 바쁘면 톡 60ms 가 길어진다. */
        var lastHoldMs = 0L
            private set

        /**
         * 앞선 시험이 손가락을 든 채 멈췄으면(단언 실패 · 중단 — 뗌을 안 보냄) 시스템 입력의 '주입 장치' 상태에 그 손가락이 눌린 채 남아,
         * 다음 첫 누름(ACTION_DOWN)을 'pointers already down' 으로 버린다(injectInputEvent → false). 첫 누름 전에 한 번, 남았을 수 있는
         * 손가락 묶음(0 · 0-1 · 0-2)마다 ACTION_CANCEL 을 넣어 비운다 — 남은 묶음과 같은 하나만 받아들여지고 나머지는 버려진다(결과는 보지 않는다).
         * 12-22 실측: 고장 판(RED) 시험이 쥔 채 실패한 뒤 같은 에뮬레이터의 다음 시험 첫 누름이 모두 버려졌다.
         */
        private fun clearStale() {
            if (staleCleared) return
            staleCleared = true
            for (n in 1..3) {
                val now = SystemClock.uptimeMillis()
                val props = Array(n) { i -> MotionEvent.PointerProperties().apply { id = i; toolType = MotionEvent.TOOL_TYPE_FINGER } }
                val coords = Array(n) { MotionEvent.PointerCoords().apply { x = 1f; y = 1f; pressure = 1f; size = 1f } }
                val e = MotionEvent.obtain(now, now, MotionEvent.ACTION_CANCEL, n, props, coords, 0, 0, 1f, 1f, 0, 0, InputDevice.SOURCE_TOUCHSCREEN, 0)
                instrumentation.uiAutomation.injectInputEvent(e, true)
                e.recycle()
            }
        }

        fun at(id: Int): Pair<Float, Float>? = down[id]
        fun isDown(id: Int): Boolean = down.containsKey(id)

        fun press(id: Int, p: Pair<Float, Float>) {
            clearStale()
            if (down.containsKey(id)) lift(id)
            if (down.isEmpty()) {
                downTime = SystemClock.uptimeMillis()
                down[id] = p
                send(MotionEvent.ACTION_DOWN)
            } else {
                down[id] = p
                val index = down.keys.indexOf(id)
                send(MotionEvent.ACTION_POINTER_DOWN or (index shl MotionEvent.ACTION_POINTER_INDEX_SHIFT))
            }
        }

        fun moveTo(id: Int, p: Pair<Float, Float>) {
            if (!down.containsKey(id)) return
            down[id] = p
            send(MotionEvent.ACTION_MOVE)
        }

        /** 사람 손처럼 [durationMs] 동안 12걸음으로 끈다. */
        fun slide(id: Int, from: Pair<Float, Float>, to: Pair<Float, Float>, durationMs: Long) {
            val steps = 12
            for (i in 1..steps) {
                Thread.sleep(durationMs / steps)
                moveTo(id, from.first + (to.first - from.first) * i / steps to from.second + (to.second - from.second) * i / steps)
            }
        }

        fun lift(id: Int) {
            if (!down.containsKey(id)) return
            if (down.size == 1) {
                send(MotionEvent.ACTION_UP)
            } else {
                val index = down.keys.indexOf(id)
                send(MotionEvent.ACTION_POINTER_UP or (index shl MotionEvent.ACTION_POINTER_INDEX_SHIFT))
            }
            down.remove(id)
        }

        fun liftAll() {
            for (id in down.keys.toList().reversed()) lift(id)
        }

        private fun send(action: Int) {
            val ids = down.keys.toList()
            val props = Array(ids.size) { i -> MotionEvent.PointerProperties().apply { id = ids[i]; toolType = MotionEvent.TOOL_TYPE_FINGER } }
            val coords = Array(ids.size) { i ->
                MotionEvent.PointerCoords().apply {
                    x = down.getValue(ids[i]).first
                    y = down.getValue(ids[i]).second
                    pressure = 1f
                    size = 1f
                }
            }
            val at = SystemClock.uptimeMillis()
            if (action == MotionEvent.ACTION_UP) lastHoldMs = at - downTime
            val e = MotionEvent.obtain(downTime, at, action, ids.size, props, coords, 0, 0, 1f, 1f, 0, 0, InputDevice.SOURCE_TOUCHSCREEN, 0)
            assertTrue("터치를 넣지 못했다($action)", instrumentation.uiAutomation.injectInputEvent(e, true))
            e.recycle()
        }
    }

    /** 톡(누름 60ms). 다른 손가락이 눌려 있어도 된다. */
    fun tap(p: Pair<Float, Float>, finger: Int = TAP_FINGER) {
        fingers.press(finger, p)
        Thread.sleep(60)
        fingers.lift(finger)
    }

    fun tapTag(tag: String) = tap(center(tag))

    /** 글자 넣기(키 이벤트 — 시스템 입력 길). */
    fun type(text: String) = instrumentation.sendStringSync(text)

    /** 화면 키보드가 떠 있으면 뒤로 키로 닫는다(안 떠 있으면 아무것도 안 한다 — 뒤로 키가 화면을 닫지 않게). */
    fun hideKeyboardIfShown() {
        val shown = onMain {
            val decor = activity()?.window?.decorView ?: return@onMain false
            ViewCompat.getRootWindowInsets(decor)?.isVisible(WindowInsetsCompat.Type.ime()) == true
        }
        if (shown) {
            instrumentation.sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)
            Thread.sleep(600)
        }
    }

    // ------------------------------------------------------------------ 자리(의미 나무 꼬리표 → 화면 픽셀)

    fun <T> onMain(block: () -> T): T {
        var out: Result<T>? = null
        instrumentation.runOnMainSync { out = runCatching(block) }
        return out!!.getOrThrow()
    }

    private fun composeRoots(v: View, out: MutableList<ViewRootForTest>) {
        if (v is ViewRootForTest) out += v
        if (v is ViewGroup) for (i in 0 until v.childCount) composeRoots(v.getChildAt(i), out)
    }

    private fun walk(n: SemanticsNode, visit: (SemanticsNode) -> Unit) {
        visit(n)
        for (c in n.children) walk(c, visit)
    }

    /**
     * 꼬리표가 [match] 에 맞는 노드(꼬리표 · 화면 자리 · 꺼짐) 전부(메인 스레드에서 읽는다).
     * 이 앱 프로세스의 창 전부를 본다(WindowInspector.getGlobalWindowViews · API 29+) — 앱 셸의 기권 확인 같은
     * 따로 뜬 대화상자 창(GameConfirmBox · LocalBoardSheetsInWindow)은 활동 decorView 밑에 없다(12-22 셸 시험이 여기서 막혔다).
     * 화면 자리 = 노드의 창 안 자리 + 그 창의 화면 자리.
     */
    fun nodes(match: (String) -> Boolean): List<Node> = onMain {
        val all = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) WindowInspector.getGlobalWindowViews() else emptyList()
        val windows: List<View> = all.filter { it.isAttachedToWindow && it.isShown }
            .ifEmpty { listOfNotNull(activity()?.window?.decorView) }
        val roots = mutableListOf<ViewRootForTest>().also { out -> windows.forEach { composeRoots(it, out) } }
        val found = mutableListOf<Node>()
        for (root in roots) {
            val loc = IntArray(2).also { root.view.rootView.getLocationOnScreen(it) }
            walk(root.semanticsOwner.unmergedRootSemanticsNode) { n ->
                val tag = n.config.getOrNull(SemanticsProperties.TestTag)
                if (tag != null && match(tag)) {
                    found += Node(
                        tag, n.boundsInWindow.translate(loc[0].toFloat(), loc[1].toFloat()), SemanticsProperties.Disabled in n.config,
                        SemanticsActions.OnClick in n.config,
                    )
                }
            }
        }
        found
    }

    data class Node(val tag: String, val bounds: Rect, val disabled: Boolean, val clickable: Boolean) {
        val center: Pair<Float, Float> get() = bounds.center.x to bounds.center.y
    }

    fun nodeOrNull(tag: String): Node? = nodes { it == tag }.firstOrNull()
    fun exists(tag: String): Boolean = nodeOrNull(tag) != null
    fun bounds(tag: String): Rect = nodeOrNull(tag)?.bounds ?: throw AssertionError("화면에 '$tag' 가 없다")
    fun center(tag: String): Pair<Float, Float> = bounds(tag).center.let { it.x to it.y }

    fun waitTag(tag: String, timeoutMs: Long = 20_000) {
        if (!waitFor(timeoutMs) { exists(tag) }) throw AssertionError("'$tag' 가 ${timeoutMs}ms 안에 안 섰다")
    }

    fun waitFor(timeoutMs: Long, ok: () -> Boolean): Boolean {
        val until = SystemClock.uptimeMillis() + timeoutMs
        while (SystemClock.uptimeMillis() < until) {
            if (ok()) return true
            Thread.sleep(50)
        }
        return ok()
    }

    // ------------------------------------------------------------------ 기록

    val evidence: File
        get() = File(instrumentation.targetContext.getExternalFilesDir(null), "evidence/$name").apply { mkdirs() }

    fun report(key: String, line: String) {
        Log.i("AINGCHECK-TOUCH", "$key | $line")
        File(evidence, "$name-results.txt").appendText("$key | $line\n")
    }

    fun shot(label: String) {
        val bitmap = instrumentation.uiAutomation.takeScreenshot() ?: return
        File(evidence, "$name-$label.png").outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
    }

    companion object {
        const val TAP_FINGER = 9
    }
}
