package com.yehsung.aingcheck.android.screens.session

import androidx.compose.ui.test.ComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.runComposeUiTest
import com.yehsung.aingcheck.core.session.AuthRoute
import com.yehsung.aingcheck.core.wire.models.AppBootstrap
import com.yehsung.aingcheck.core.wire.models.ClientReleaseResponse
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.screens.session.LoginText
import com.yehsung.aingcheck.ui.screens.session.SessionTags
import com.yehsung.aingcheck.ui.screens.session.SignUpTags
import com.yehsung.aingcheck.ui.screens.session.SocialTags
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.cancel
import kotlinx.coroutines.test.TestScope
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** 〔판 20 · 대표 #d_zBotGWyurUNK〕 첫 화면(두 단추) → 이메일 화면 → 재설정, 그리고 되돌아오기. 한 줄 · 친 글 · 비밀번호가 어디까지 따라가는지. */
@OptIn(ExperimentalTestApi::class)
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], qualifiers = "w360dp-h740dp-xhdpi")
class SignedOutEntryTest {
    private fun scene(social: Boolean?, notice: String? = null, initial: AuthRoute? = null, body: ComposeUiTest.(ScreenHarness) -> Unit) {
        val scope = TestScope()
        val h = ScreenHarness(scope, DemoFixtures(emptyList()))
        if (social != null) h.session.serverGate.applyRelease(ClientReleaseResponse(status = "ok", features = AppBootstrap.Features(socialLogin = social)))
        h.session.notice = notice
        try {
            runComposeUiTest {
                setContent { AingTheme(dark = false) { SignedOutEntry(h.session, initialRoute = initial) } }
                waitForIdle()
                body(h)
            }
        } finally {
            scope.cancel()
        }
    }

    @Test
    fun emailFailureAndPasswordStayBehindWhenGoingBack() = scene(social = true, notice = "다시 로그인 필요") { h ->
        onNodeWithText("다시 로그인 필요").assertExists()
        onNodeWithTag(SessionTags.EMAIL).assertDoesNotExist()
        onNodeWithTag(SessionTags.EMAIL_SIGN_IN).performScrollTo().performClick()
        waitForIdle()
        // 끊긴 까닭은 이메일 화면으로 따라오지 않는다.
        onNodeWithText(LoginText.emailSignInTitle).assertExists()
        assertNull(h.session.notice)
        onNodeWithTag(SessionTags.EMAIL).performTextInput("dawn@aing.example")
        onNodeWithTag(SessionTags.PASSWORD).performTextInput("wrong")
        runOnUiThread { h.session.notice = "이메일 또는 비밀번호 오류" }
        waitForIdle()
        onNodeWithText("이메일 또는 비밀번호 오류").assertExists()

        // 재설정: 친 이메일을 들고 간다. 돌아와도 이메일 화면은 그대로.
        onNodeWithTag(SessionTags.FORGOT).performScrollTo().performClick()
        waitForIdle()
        onNodeWithTag(SignUpTags.EMAIL).assertTextContains("dawn@aing.example")
        onNodeWithContentDescription("뒤로").performClick()
        waitForIdle()
        onNodeWithTag(SessionTags.EMAIL).assertTextContains("dawn@aing.example")

        onNodeWithContentDescription("뒤로").performClick()
        waitForIdle()
        onNodeWithTag(SocialTags.GOOGLE).assertExists()
        onNodeWithText("이메일 또는 비밀번호 오류").assertDoesNotExist()
        onNodeWithText("다시 로그인 필요").assertExists()

        // 다시 들어가면 이메일은 남고 비밀번호는 비어 있다.
        onNodeWithTag(SessionTags.EMAIL_SIGN_IN).performScrollTo().performClick()
        waitForIdle()
        onNodeWithTag(SessionTags.EMAIL).assertTextContains("dawn@aing.example")
        assertEquals("", onNodeWithTag(SessionTags.PASSWORD).fetchSemanticsNode().config[androidx.compose.ui.semantics.SemanticsProperties.EditableText].text)
    }

    /** 답을 모르면 두 단추 · 옛 판이 저장해 둔 가입 화면은 첫 화면으로. */
    @Test
    fun restoredSignUpGoesToTheTwoButtonsUnlessTheServerSaysClosed() {
        scene(social = null, initial = AuthRoute.SignUp) {
            onNodeWithTag(SocialTags.GOOGLE).assertExists()
            onNodeWithTag(SessionTags.EMAIL_SIGN_IN).assertExists()
        }
        scene(social = false, initial = AuthRoute.SignUp) { onNodeWithTag(SignUpTags.EMAIL).assertExists() }
    }

    /** '닫힘'이면 옛 화면. 화면이 떠 있는 동안 열리면 이메일 가입에서 첫 화면으로. */
    @Test
    fun closedServerKeepsTheOldScreenUntilItOpens() = scene(social = false) { h ->
        onNodeWithTag(SessionTags.EMAIL).assertExists()
        onNodeWithTag(SocialTags.GOOGLE).assertDoesNotExist()
        onNodeWithTag(SessionTags.SIGN_UP).performScrollTo().performClick()
        waitForIdle()
        onNodeWithTag(SignUpTags.EMAIL).assertExists()
        runOnUiThread { h.session.serverGate.applyRelease(ClientReleaseResponse(status = "ok", features = AppBootstrap.Features(socialLogin = true))) }
        waitForIdle()
        onNodeWithTag(SocialTags.GOOGLE).assertExists()
        onNodeWithTag(SignUpTags.EMAIL).assertDoesNotExist()
    }

    /** 미확인 계정의 출구는 이메일 화면에 남는다. */
    @Test
    fun unconfirmedAccountStillReachesTheCodeScreen() = scene(social = true) { h ->
        onNodeWithTag(SessionTags.EMAIL_SIGN_IN).performScrollTo().performClick()
        waitForIdle()
        runOnUiThread { h.session.notice = "이메일 확인 필요" }
        waitForIdle()
        onNodeWithTag(SessionTags.CONFIRM_EXIT).assertExists()
    }
}
