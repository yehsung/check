// 원본: Sources/CheckMobileKit/Me/MeGrassDetailView.swift @ 3bd04bd (칸을 탭하면 아래 고정 막대에 그 날 값 · 하루 전/뒤 · 미래 칸 탭은 선택 유지)
//
// 데모 픽스처로 루트 새로고침을 끝낸 나 스토어(오늘 = 2026-09-17 목)를 잔디 상세에 얹고 누름이 막대의 날짜를 바꾸는지 잰다(java.awt.headless=true).
// 기준선(다른 입력): 미래 칸(같은 주 토요일)을 누르면 막대는 그대로다 — 과거 칸 누름과 결과가 갈려야 시험이 뜻이 있다.
package com.yehsung.aingcheck.ui.screens.me

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.click
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.assertContentDescriptionEquals
import com.yehsung.aingcheck.core.stores.me.MeWorkSpanText
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Density
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.me.MeGrassAxis
import com.yehsung.aingcheck.core.stores.me.MeStore
import com.yehsung.aingcheck.core.stores.me.MeText
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenScenes
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class)
class GrassDetailInteractionDesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private fun date(store: MeStore, cell: GrassCell): String =
        MeText.grassDetailDate(SwiftDate(store.dailyGrid.weekStart), cell.week, cell.weekday)

    private fun scope() = CoroutineScope(SupervisorJob() + Dispatchers.Unconfined)

    @Test
    fun opensOnTodayStepsBackAndForward() {
        val store = ScreenScenes.me()
        runComposeUiTest { stepping(store) }
    }

    private fun androidx.compose.ui.test.ComposeUiTest.stepping(store: MeStore) {
        val grid = store.dailyGrid
        val today = requireNotNull(GrassDetailRules.latest(grid.weeks, grid.days))
        assertEquals(3, today.weekday, "픽스처 오늘은 목요일(2026-09-17)")
        setContent { AingTheme(dark = false) { Box(Modifier.size(380.dp, 820.dp)) { GrassDetailScreen(store, MeGrassAxis.work, scope()) } } }

        onNodeWithText(date(store, today)).assertExists()
        onNodeWithTag(GrassDetailTags.STEP_FORWARD).assertIsNotEnabled()
        onNodeWithTag(GrassDetailTags.STEP_BACK).assertIsEnabled().performClick()
        waitForIdle()
        onNodeWithText(date(store, GrassCell(today.week, today.weekday - 1))).assertExists()
        onNodeWithText(date(store, today)).assertDoesNotExist()
        onNodeWithTag(GrassDetailTags.STEP_FORWARD).assertIsEnabled().performClick()
        waitForIdle()
        onNodeWithText(date(store, today)).assertExists()
    }

    @Test
    fun tappingAPastCellSelectsItButAFutureCellKeepsTheSelection() {
        val store = ScreenScenes.me()
        runComposeUiTest { tapping(store) }
    }

    private fun androidx.compose.ui.test.ComposeUiTest.tapping(store: MeStore) {
        val grid = store.dailyGrid
        val today = requireNotNull(GrassDetailRules.latest(grid.weeks, grid.days))
        setContent { AingTheme(dark = false) { Box(Modifier.size(380.dp, 820.dp)) { GrassDetailScreen(store, MeGrassAxis.work, scope()) } } }

        // 기준선: 오늘 주 토요일(미래) — 막대는 오늘 그대로.
        onNodeWithTag(GrassDetailTags.row(today.week)).performScrollTo().performTouchInput { click(Offset(width * (5 + 0.5f) / 7f, height / 2f)) }
        waitForIdle()
        onNodeWithText(date(store, today)).assertExists()

        // 과거 칸: 오늘 주 월요일.
        onNodeWithTag(GrassDetailTags.row(today.week)).performTouchInput { click(Offset(width * 0.5f / 7f, height / 2f)) }
        waitForIdle()
        val monday = GrassCell(today.week, 0)
        assertTrue(monday != today)
        onNodeWithText(date(store, monday)).assertExists()
        onNodeWithText(date(store, today)).assertDoesNotExist()
    }

    // 〔판 16 다음 · 미룬 B47〕 없으면: 들어오자마자 구간이 펼쳐져 막대가 길거나 · 날짜 칸을 눌러도 그날 구간이 안 서거나 · 같은 칸을 다시 눌러도 안 접힌다.
    @Test
    fun tappingADayExpandsItsSpansAndTappingAgainFolds() {
        val store = ScreenScenes.me()
        runComposeUiTest { spans(store) }
    }

    private fun androidx.compose.ui.test.ComposeUiTest.spans(store: MeStore) {
        val grid = store.dailyGrid
        val today = requireNotNull(GrassDetailRules.latest(grid.weeks, grid.days))
        // 근무가 있는 지난 날 하나(오늘 주에서 — 같은 줄을 누른다).
        val day = (0 until today.weekday).first { grid.seconds[today.week][it] > 0 }
        val spans = store.workSpansByDay[grid.date(today.week, day)].orEmpty()
        assertTrue(spans.isNotEmpty(), "픽스처: 그날 구간이 있다")
        setContent { AingTheme(dark = false) { Box(Modifier.size(380.dp, 820.dp)) { GrassDetailScreen(store, MeGrassAxis.work, scope()) } } }
        fun shown() = onAllNodesWithTag(GrassDetailTags.SPANS).fetchSemanticsNodes().isNotEmpty()
        assertTrue(!shown(), "들어올 때(자동 선택)는 접혀 있다")
        val row = onNodeWithTag(GrassDetailTags.row(today.week)).performScrollTo()
        row.performTouchInput { click(Offset(width * (day + 0.5f) / 7f, height / 2f)) }
        waitForIdle()
        assertTrue(shown(), "날짜 칸을 누르면 펼친다")
        // 화면에는 '09:45 – 11:40'(맥 WorkDaySegmentText) · 화면 읽기는 '09:45부터 11:40까지'(줄표를 읽지 않게).
        val dayStart = grid.date(today.week, day)
        onNodeWithText(MeWorkSpanText.range(spans.first(), dayStart), useUnmergedTree = true).assertExists()
        onNodeWithTag(GrassDetailTags.span(0)).assertContentDescriptionEquals(
            listOfNotNull(MeWorkSpanText.spoken(spans.first(), dayStart), MeWorkSpanText.reason(spans.first().autoClosedReason)).joinToString(", "),
        )
        assertEquals(1, onAllNodesWithTag(GrassDetailTags.span(spans.lastIndex)).fetchSemanticsNodes().size, "그날 구간 수만큼 줄")
        row.performTouchInput { click(Offset(width * (day + 0.5f) / 7f, height / 2f)) }
        waitForIdle()
        assertTrue(!shown(), "같은 칸을 다시 누르면 접는다")
    }

    // 〔B47 · 맥 글 맞추기 12-18〕 없으면: 구간이 많은 날 막대가 끝없이 길어지거나 · '외 N개' 가 안 서거나 ·
    //   360dp·큰 글자에서 까닭이 시각 옆에서 글자 단위로 찢어지거나(까닭은 통째로 다음 줄로) · 시각 글이 바뀐다.
    @Test
    fun manySpansFoldAndTheReasonDropsBelowOnANarrowLargeTextScreen() {
        val store = ScreenScenes.me(extraWorkSessions = nineSpanDay())
        runComposeUiTest { folding(store, narrow = true) }
    }

    // 기준선(다른 입력): 넓은 화면·보통 글자면 까닭은 시각과 같은 줄 끝(맥과 같은 모양) — 위 시험의 '다음 줄'이 늘 참이 아니다.
    @Test
    fun theReasonStaysOnTheSameLineOnAWideScreen() {
        val store = ScreenScenes.me(extraWorkSessions = nineSpanDay())
        runComposeUiTest { folding(store, narrow = false) }
    }

    private fun nineSpanDay(): String {
        // 9/16(수) KST 00:10 부터 한 시간마다 20분씩 일곱 건(첫 건은 장시간 미확인으로 자동 종료) + 픽스처 두 건 = 아홉.
        val extra = (0 until 7).joinToString(",") { i ->
            val h = (15 + i) % 24
            val d = if (15 + i >= 24) "16" else "15"
            val reason = if (i == 0) ""","auto_closed_reason":"long_session"""" else ""
            """{"id":"b47-$i","user_id":"d0000000-0000-4000-8000-000000000001","started_at":"2026-09-${d}T${h.toString().padStart(2, '0')}:10:00+00:00","ended_at":"2026-09-${d}T${h.toString().padStart(2, '0')}:30:00+00:00","duration_seconds":1200$reason}"""
        }
        return extra
    }

    private fun androidx.compose.ui.test.ComposeUiTest.folding(store: MeStore, narrow: Boolean) {
        val grid = store.dailyGrid
        val today = requireNotNull(GrassDetailRules.latest(grid.weeks, grid.days))
        val day = 2 // 수요일 9/16
        val dayStart = grid.date(today.week, day)
        assertEquals(9, store.workSpansByDay[dayStart].orEmpty().size, "픽스처: 그날 구간 아홉")
        setContent {
            val base = LocalDensity.current
            CompositionLocalProvider(LocalDensity provides Density(base.density, fontScale = if (narrow) 1.6f else 1f)) {
                AingTheme(dark = narrow) { Box(Modifier.size(if (narrow) 360.dp else 412.dp, 820.dp)) { GrassDetailScreen(store, MeGrassAxis.work, scope()) } }
            }
        }
        val row = onNodeWithTag(GrassDetailTags.row(today.week)).performScrollTo()
        row.performTouchInput { click(Offset(width * (day + 0.5f) / 7f, height / 2f)) }
        waitForIdle()
        assertEquals(5, (0 until 9).count { onAllNodesWithTag(GrassDetailTags.span(it)).fetchSemanticsNodes().isNotEmpty() }, "다섯 줄만")
        onNodeWithTag(GrassDetailTags.SPAN_OVERFLOW).assertTextEquals("외 4개")
        val range = onNodeWithText("00:10 – 00:30", useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
        val reason = onNodeWithText("장시간 미확인으로 자동 종료", useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
        if (narrow) {
            assertTrue(reason.top >= range.bottom - 0.5f, "좁고 큰 글자면 까닭은 다음 줄 — 시각 $range · 까닭 $reason")
            assertTrue(reason.height < range.height * 1.6f, "까닭은 한 줄로(글자 단위로 찢어지지 않는다) — $reason")
        } else {
            assertTrue(reason.left > range.right && reason.top < range.bottom, "넓으면 같은 줄 끝 — 시각 $range · 까닭 $reason")
        }
    }
}
