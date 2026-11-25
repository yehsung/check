// 계약: WBS WP-13(로그인 전 받은 초대 링크 → 가입 초대 칸 · legacy 지금 탭 합류 카드에 코드 채움 — A-30)
// 〔판 10 · WP-13〕 코드 칸은 처음 그릴 때만 흐름 값을 읽는다(칸 → 흐름 한 방향). 그래서 **이미 떠 있는** 칸에 링크가 코드를 채우면
// `TeamJoinForm.prefillCode` 의 신호로 칸 글을 갈아 끼워야 한다 — 기준선: 신호 없이 흐름만 바꾸면 떠 있는 칸은 그대로다.
package com.yehsung.aingcheck.ui.screens.session

import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.test.runComposeUiTest
import com.yehsung.aingcheck.core.session.signup.SignUpStore
import com.yehsung.aingcheck.core.wire.models.AppBootstrap
import com.yehsung.aingcheck.core.wire.models.ClientReleaseResponse
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.runTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals

@OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
class TeamJoinFieldsPrefillDesktopTest {
    /** 칸의 글(자리표시 글자는 빼고 — 입력된 값만). */
    private fun typed(text: String) = SemanticsMatcher.expectValue(SemanticsProperties.EditableText, AnnotatedString(text))

    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    @Test
    fun prefillReplacesTheTextOfAFieldAlreadyOnScreen() = runTest {
        val h = ScreenHarness(this, DemoFixtures(emptyList()))
        h.session.serverGate.applyRelease(
            ClientReleaseResponse(status = "ok", platform = "android", minBuild = 1, mode = "legacy", gate = "off", features = AppBootstrap.Features()),
        )
        val form = SignUpStore(h.session).teamForm
        runComposeUiTest {
            setContent { W4cDesktopSnapshots.frame(false, 390, 400) { TeamJoinFields(form, onSubmit = {}) }() }
            waitForIdle()
            onNodeWithTag(TeamTags.TEAM_CODE, useUnmergedTree = true).assert(typed(""))
            // 기준선: 흐름만 바꾸면(신호 없음) 떠 있는 칸은 그대로다 — 칸이 흐름을 처음에만 읽는다.
            runOnIdle { form.teamCode.value = "ZZZZ0000" }
            waitForIdle()
            onNodeWithTag(TeamTags.TEAM_CODE, useUnmergedTree = true).assert(typed(""))
            // 링크가 채운다 → 칸 글이 따라온다(그 뒤 칸 → 흐름 쓰기도 같은 값).
            runOnIdle { form.prefillCode("K7Q2M9XA") }
            waitForIdle()
            onNodeWithTag(TeamTags.TEAM_CODE, useUnmergedTree = true).assert(typed("K7Q2M9XA"))
            assertEquals("K7Q2M9XA", form.teamCode.value)
        }
    }
}
