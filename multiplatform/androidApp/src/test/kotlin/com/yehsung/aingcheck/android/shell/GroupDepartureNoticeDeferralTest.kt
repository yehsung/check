// 〔12-22 · 입력 연결 검토 안드로이드 4번〕 그룹 떠남 한 줄은 판 화면이 떠 있는 동안 미룬다 — 바닥 토스트가 조작 띠(탱크 막대 · 지뢰)를 덮지 않게.
//  ① 규칙: 판 화면이면 null(안 그림) · 아니면 그 글 그대로. ② 셸 배선(소스 계약 — 주석 걷음): AingShell 이 이 규칙에 GamesStore.isAnyMatchScreenVisible 를 넘긴다.
//  ③ 그린 덮개: 판 화면 동안은 토스트가 없고, 판 화면이 닫히면 그때 뜬다(스토어 글은 그대로).
package com.yehsung.aingcheck.android.shell

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.io.File

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], qualifiers = "w393dp-h852dp")
class GroupDepartureNoticeDeferralTest {
    @get:Rule
    val compose = createComposeRule()

    private val line = "‘주말 스터디’ 그룹에서 나가게 됐어요"

    @Test
    fun ruleHidesTheLineWhileAMatchScreenIsUp() {
        assertNull(GroupDepartureNoticeRules.shownText(line, matchScreenUp = true))
        assertEquals(line, GroupDepartureNoticeRules.shownText(line, matchScreenUp = false))
        assertNull(GroupDepartureNoticeRules.shownText(null, matchScreenUp = false))
    }

    @Test
    fun shellPassesTheMatchScreenFlag() {
        val file = File("src/main/kotlin/com/yehsung/aingcheck/android/shell/AingShell.kt")
        assertTrue("없다: ${file.absolutePath}", file.isFile)
        val src = file.readText().lineSequence().map { it.substringBefore("//") }.joinToString("\n")
        assertTrue(
            "셸이 그룹 떠남 한 줄을 판 화면 동안 미루지 않는다",
            "text = GroupDepartureNoticeRules.shownText(phone.groups.departureNotice, phone.games.isAnyMatchScreenVisible)" in src,
        )
    }

    @Test
    fun overlayStaysHiddenDuringTheMatchAndShowsAfterIt() {
        var matchUp by mutableStateOf(true)
        var stored: String? by mutableStateOf(line)
        compose.setContent {
            Box(Modifier.fillMaxSize()) {
                GroupDepartureNoticeOverlay(
                    text = GroupDepartureNoticeRules.shownText(stored, matchUp), tabBarShown = false, onDismiss = { stored = null },
                    modifier = Modifier.align(Alignment.BottomCenter),
                )
            }
        }
        compose.waitForIdle()
        compose.onAllNodesWithTag(GroupDepartureNoticeMetrics.TAG, useUnmergedTree = true).assertCountEquals(0)
        // 판 화면 동안 4초가 지나도 글은 스토어에 남는다(미룸 — 지우지 않는다).
        compose.mainClock.advanceTimeBy(GroupDepartureNoticeMetrics.SHOW_MILLIS + 500)
        assertEquals(line, stored)
        matchUp = false
        compose.waitForIdle()
        compose.onAllNodesWithTag(GroupDepartureNoticeMetrics.TAG, useUnmergedTree = true).assertCountEquals(1)
    }
}
