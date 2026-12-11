// 〔B5 · 새 디자인 동작 바뀜 — 대표 #d_UZXsEuAZkARC〕 가운데 확인 창(M3 AlertDialog) → 아래 확인 시트(C20 ConfirmSheet).
// 인계: .claude/mobile-design-1207/handoff/behavior-1208.md B5 — 뒤로 = 취소 · 확인 = 같은 결과 · 읽는 차례(제목 → 설명 → 확인 → 취소) · Windows 엔터/esc.
package com.yehsung.aingcheck.ui.components.kit

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.pressKey
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.ui.screens.session.LocalDesktopWording
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class)
class ConfirmSheetDesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private val log = mutableListOf<String>()

    @Test
    fun readsTitleMessageConfirmCancelInOrderAndEachButtonDoesItsOneThing() {
        runComposeUiTest {
            var open by mutableStateOf(true)
            setContent {
                AingTheme(dark = false) {
                    Box(Modifier.size(390.dp, 800.dp)) {
                        if (open) ConfirmSheet(
                            title = "근무를 끝낼까요?", message = "지금까지 시간이 기록돼요.", confirmText = "근무 종료",
                            onConfirm = { log += "confirm"; open = false }, onDismiss = { log += "dismiss"; open = false },
                        )
                    }
                }
            }
            waitForIdle()
            val title = onNodeWithTag(ConfirmSheetTags.TITLE).fetchSemanticsNode()
            val message = onNodeWithTag(ConfirmSheetTags.MESSAGE).fetchSemanticsNode()
            val confirm = onNodeWithTag(ConfirmSheetTags.CONFIRM).fetchSemanticsNode()
            val cancel = onNodeWithTag(ConfirmSheetTags.CANCEL).fetchSemanticsNode()
            assertTrue(SemanticsProperties.Heading in title.config, "제목이 머리로 읽혀야 한다")
            val tops = listOf(title, message, confirm, cancel).map { it.positionInRoot.y }
            assertEquals(tops.sorted(), tops, "읽는 차례 = 위에서 아래(제목 → 설명 → 확인 → 취소)")
            // 아래 시트: 확인 단추가 화면 아래 절반에 있다(옛 가운데 창은 가운데).
            assertTrue(cancel.boundsInRoot.bottom > 800f * DENSITY * 0.75f, "취소 단추가 화면 아래쪽에 있어야 한다(아래 시트) — ${cancel.boundsInRoot}")
            onNodeWithTag(ConfirmSheetTags.CONFIRM).performClick()
            waitForIdle()
            onNodeWithTag(ConfirmSheetTags.SHEET).assertDoesNotExist()
        }
        assertEquals(listOf("confirm"), log)
        log.clear()
        runComposeUiTest {
            var open by mutableStateOf(true)
            setContent {
                AingTheme(dark = true) {
                    if (open) ConfirmSheet("나갈까요?", "나가기", onConfirm = { log += "confirm" }, onDismiss = { log += "dismiss"; open = false }, destructive = false)
                }
            }
            waitForIdle()
            onNodeWithTag(ConfirmSheetTags.MESSAGE).assertDoesNotExist()
            onNodeWithTag(ConfirmSheetTags.CANCEL).performClick()
            waitForIdle()
            onNodeWithTag(ConfirmSheetTags.SHEET).assertDoesNotExist()
        }
        assertEquals(listOf("dismiss"), log)
    }

    /** 보내는 중: 확인 단추 도는 원 · 두 단추 다 막힘 · esc 로도 안 닫힌다. */
    @Test
    fun busyBlocksBothButtonsAndClosing() {
        runComposeUiTest {
            setContent {
                CompositionLocalProvider(LocalDesktopWording provides true) {
                    AingTheme(dark = false) { ConfirmSheet("기권할까요?", "기권", onConfirm = { log += "confirm" }, onDismiss = { log += "dismiss" }, busy = true) }
                }
            }
            waitForIdle()
            onNodeWithTag(ConfirmSheetTags.CONFIRM).assertIsNotEnabled()
            onNodeWithTag(ConfirmSheetTags.CANCEL).assertIsNotEnabled()
            onNodeWithTag(ConfirmSheetTags.SHEET).performKeyInput { pressKey(Key.Escape) }
            onNodeWithTag(ConfirmSheetTags.SHEET).performKeyInput { pressKey(Key.Enter) }
            waitForIdle()
            onNodeWithTag(ConfirmSheetTags.SHEET).assertExists()
        }
        assertEquals(emptyList(), log)
    }

    /** Windows: 열리면 키 초점이 시트에 · 엔터 = 확인 · esc = 취소. 폰 글(데스크톱 아님)에서는 시트가 키 초점을 뺏지 않는다. */
    @Test
    fun windowsEnterConfirmsEscapeCancels() {
        for (key in listOf(Key.Enter, Key.Escape)) {
            runComposeUiTest {
                var open by mutableStateOf(true)
                setContent {
                    CompositionLocalProvider(LocalDesktopWording provides true) {
                        AingTheme(dark = false) {
                            if (open) ConfirmSheet("차단할까요?", "차단", onConfirm = { log += "confirm"; open = false }, onDismiss = { log += "dismiss"; open = false })
                        }
                    }
                }
                waitForIdle()
                onNodeWithTag(ConfirmSheetTags.SHEET).assert(SemanticsMatcher.expectValue(SemanticsProperties.Focused, true))
                onNodeWithTag(ConfirmSheetTags.CONFIRM).assertIsEnabled()
                onNodeWithTag(ConfirmSheetTags.SHEET).performKeyInput { pressKey(key) }
                waitForIdle()
                onNodeWithTag(ConfirmSheetTags.SHEET).assertDoesNotExist()
            }
        }
        assertEquals(listOf("confirm", "dismiss"), log)
        runComposeUiTest {
            setContent { AingTheme(dark = false) { ConfirmSheet("차단할까요?", "차단", onConfirm = {}, onDismiss = {}) } }
            waitForIdle()
            onNodeWithTag(ConfirmSheetTags.SHEET).assert(SemanticsMatcher.keyNotDefined(SemanticsActions.RequestFocus))
        }
    }

    private companion object {
        const val DENSITY = 1f
    }
}
