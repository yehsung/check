// 〔판 23〕 위젯이 한 번 그려져 살아 있는 동안 값이 바뀌면 새 값이 나오는가(위젯 넷 모두).
// 판 22 까지: Glance 는 살아 있는 그림에 온 updateAll 로 provideGlance 를 다시 부르지 않아, 근무를 시작해도 '근무 안 함'에 머물렀다.
// 그림 한 번만 굽는 AingWidgetRenderTest 는 이 고장을 못 본다 — 여기서는 그림을 살려 둔 채(runComposition) 값을 바꾼다.
package com.yehsung.aingcheck.android.widget

import android.appwidget.AppWidgetManager
import android.content.Context
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.RemoteViews
import android.widget.TextView
import androidx.compose.ui.unit.DpSize
import androidx.glance.ExperimentalGlanceApi
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.runComposition
import androidx.test.core.app.ApplicationProvider
import kotlinx.coroutines.launch
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeoutOrNull
import org.junit.After
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@OptIn(ExperimentalGlanceApi::class)
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = "w411dp-h891dp-xhdpi")
class AingWidgetLiveUpdateTest {
    private val context: Context get() = ApplicationProvider.getApplicationContext()

    /** 앞(근무 전)과 뒤(근무 중)의 얼굴 — 한 원천이 답만 바꾼다(앱도 원천은 그대로고 스냅숏 파일만 바뀐다). */
    private class Switching : AingWidgetFaceSource {
        @Volatile var after = false
        override fun workingNow(nowMillis: Long) = WorkingNowFace.People(
            total = 1, shown = listOf(WorkingPersonFace(if (after) "뒤사람" else "앞사람", true, "0:01")),
            namesLine = if (after) "뒤사람" else "앞사람", teammateCount = 1, otherCount = 0, footer = "우리 팀 1", ago = "방금",
        )
        override fun myToday(nowMillis: Long) = MyTodayFace.Me(
            characterId = "aing", stateTitle = if (after) "근무 중" else "근무 안 함", tone = if (after) WidgetTone.Working else WidgetTone.Off,
            stateSubtitle = "오늘 누적", timerStartEpochMillis = null, todayText = if (after) "1분" else "0분", weekCaption = "이번 주 0/40시간",
            percent = 0, progress = 0f, isGoalComplete = false,
        )
        override fun todos(nowMillis: Long) = TodosFace.Rows(
            rows = listOf(TodoRowFace("0a000000-0000-4000-8000-00000000000a", if (after) "뒤 할 일" else "앞 할 일", false, null)),
            mediumTrailing = "남은 1개", largeSubtitle = "1개", remaining = 1, largeFooter = "방금",
        )
        override fun aiLimits(nowMillis: Long) = AILimitsFace.Limits(
            rows = listOf(LimitRowFace("Claude", if (after) "88%" else "27%", 27.0, false, false, "60%", 60.0, false, false)),
            deviceName = null, tokenToday = null, tokenRecent = null, ago = "방금",
        )
    }

    private val source = Switching()

    @After
    fun reset() {
        AingWidgetRuntime.faces = AingWidgetFaces.SignedOut
    }

    private fun texts(view: View): List<String> = when (view) {
        is TextView -> listOf(view.text.toString())
        is ViewGroup -> (0 until view.childCount).flatMap { texts(view.getChildAt(it)) }
        else -> emptyList()
    }

    private fun texts(remote: RemoteViews): List<String> = texts(remote.apply(context, FrameLayout(context)))

    /** 그림을 살려 둔 채 [change] 를 하고, [after] 가 든 새 그림이 나오는지 본다. */
    private fun check(widget: GlanceAppWidget, size: DpSize, before: String, after: String, change: suspend () -> Unit) = runBlocking {
        AingWidgetRuntime.faces = source
        source.after = false
        val drawn = Channel<List<String>>(Channel.UNLIMITED)
        val live = launch { widget.runComposition(context, sizes = listOf(size)).collect { drawn.trySend(texts(it)) } }
        suspend fun waitFor(word: String): Boolean = withTimeoutOrNull(WAIT_MS) { while (drawn.receive().none { word in it }) Unit } != null
        val name = widget.javaClass.simpleName
        try {
            assertTrue("$name 첫 그림", waitFor(before))
            source.after = true
            change()
            assertTrue("$name: 살아 있는 그림이 새 값('$after')을 그린다", waitFor(after))
        } finally {
            live.cancel()
        }
    }

    private val updateAll: suspend () -> Unit = { AingWidgetUpdater.updateAll(context) }

    @Test fun myTodayFollowsWorkStartWhileAlive() = check(MyTodayWidget(), AingWidgetSizes.small, "근무 안 함", "근무 중", updateAll)
    @Test fun workingNowFollowsWhileAlive() = check(WorkingNowWidget(), AingWidgetSizes.small, "앞사람", "뒤사람", updateAll)
    @Test fun todosFollowWhileAlive() = check(TodosWidget(), AingWidgetSizes.medium, "앞 할 일", "뒤 할 일", updateAll)
    @Test fun aiLimitsFollowWhileAlive() = check(AILimitsWidget(), AingWidgetSizes.medium, "27%", "88%", updateAll)

    /** 1분 알람 · 시스템 갱신이 수신자로 오는 길. */
    @Test
    fun systemUpdateAlsoReachesTheLiveWidget() = check(MyTodayWidget(), AingWidgetSizes.small, "근무 안 함", "근무 중") {
        MyTodayWidgetReceiver().onUpdate(context, AppWidgetManager.getInstance(context), IntArray(0))
    }

    private companion object {
        const val WAIT_MS = 10_000L
    }
}
