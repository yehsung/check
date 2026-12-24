// 〔새 디자인 4단계 · §9 로그인 · 가입 · 재설정〕 폰 새 모양(LocalPhoneDesign) — 아이폰 97c950d28 과 같은 꼴.
//  ① 스냅숏(어두움 · 밝음): 로그인(구글 · 애플 단추 켬 — [로그인] 주 단추 · 머리 28/700 · 한 줄 13 label2 · 기호 칸 22) ·
//     재설정 코드 단계(보낸 주소 칸 + 코드 칸 여섯). 기준선 = 이메일 글자 / 코드 한 자리만 다름. 골든: ui/snapshots/screens/session/desktop/phone-*.
//  ② 의미: 코드 칸 여섯은 보이지 않는 입력칸 하나가 받는다 — 꼬리표 · 화면 읽기 이름 그대로 · 숫자만 · 여섯 자까지 · [이동] 이 제출.
//  Windows(LocalPhoneDesign 기본 false)는 옛 모양 — 옛 기준 그림(login-social-light 등)이 그대로 돈다.
package com.yehsung.aingcheck.ui.screens.session

import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performImeAction
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.runComposeUiTest
import com.yehsung.aingcheck.core.session.reset.PasswordResetText
import com.yehsung.aingcheck.core.wire.models.AppBootstrap
import com.yehsung.aingcheck.core.wire.models.ClientReleaseResponse
import com.yehsung.aingcheck.ui.components.CharacterMood
import com.yehsung.aingcheck.ui.components.kit.LocalPhoneDesign
import com.yehsung.aingcheck.ui.screens.session.kit.AingButton
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonSize
import com.yehsung.aingcheck.ui.screens.session.kit.BrandHeader
import com.yehsung.aingcheck.ui.screens.session.kit.CenteredScreen
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenArt
import com.yehsung.aingcheck.ui.screens.session.kit.ScreenArt
import com.yehsung.aingcheck.ui.screens.session.kit.brandPortraitPath
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import com.yehsung.aingcheck.ui.theme.AingDimens
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals

@OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
class PhoneSessionDesignDesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private val kitArt: ScreenArt by lazy {
        ScreenArt.bundledOnly().also { art ->
            runBlocking { for (mood in listOf(CharacterMood.Working, CharacterMood.Plain)) art.bundled.get(brandPortraitPath(mood)) }
        }
    }

    private fun frame(dark: Boolean, heightDp: Int, content: @Composable () -> Unit): @Composable () -> Unit =
        W4cDesktopSnapshots.frame(dark, W, heightDp) {
            CompositionLocalProvider(LocalScreenArt provides kitArt, LocalPhoneDesign provides true) { content() }
        }

    private fun TestScope.signedOut(): ScreenHarness {
        val h = ScreenHarness(this, DemoFixtures(emptyList()))
        h.session.serverGate.applyRelease(
            ClientReleaseResponse(
                status = "ok", platform = "android", minBuild = 1, mode = "group", gate = "off",
                features = AppBootstrap.Features(groupsUi = true, socialLogin = true),
            ),
        )
        return h
    }

    private val wired = SocialSignInActions(google = {}, apple = {})

    /** 재설정 코드 단계와 같은 줄(머리 · 보낸 주소 + 코드 칸 · [확인] · 다시 받기) — 스토어를 코드 단계로 세우려면 서버 왕복이 있어 화면 몸만 같은 차례로 그린다. */
    @Composable
    private fun ResetCodeStep(code: TextFieldState) {
        CenteredScreen(Modifier) {
            BrandHeader(CharacterMood.Plain, PasswordResetText.title, PasswordResetText.codeLabel)
            CodeEntryGroup("dawn@aing.example", code, {}, Modifier.padding(top = AingDimens.space6))
            AingButton("확인", {}, Modifier.padding(top = AingDimens.space4), size = AingButtonSize.Lg, fillsWidth = true)
            ResendRow("다시 받기 (42초)", enabled = false) {}
        }
    }

    private fun login(dark: Boolean) = runTest {
        val h = signedOut()
        val mode = if (dark) "dark" else "light"
        W4cDesktopSnapshots.check(
            "screens/session", "phone-login-$mode", W, LOGIN_H,
            frame(dark, LOGIN_H) { LoginScreen(h.session, {}, {}, {}, email = rememberTextFieldState(""), social = wired) },
            frame(dark, LOGIN_H) { LoginScreen(h.session, {}, {}, {}, social = SocialSignInActions(google = {})) },
        )
    }

    /** 〔판 20〕 이메일 화면(글 단추 다음): 제목만 · 칸 둘 · [로그인] · '비밀번호를 잊었어요'. */
    private fun emailLogin(dark: Boolean) = runTest {
        val h = signedOut()
        W4cDesktopSnapshots.check(
            "screens/session", "phone-login-email-${if (dark) "dark" else "light"}", W, LOGIN_H,
            frame(dark, LOGIN_H) { EmailSignInScreen(h.session, rememberTextFieldState(""), rememberTextFieldState(""), {}, {}) },
            frame(dark, LOGIN_H) { EmailSignInScreen(h.session, rememberTextFieldState("dawn@aing.example"), rememberTextFieldState(""), {}, {}) },
        )
    }

    @Test fun emailLoginDark() = emailLogin(dark = true)
    @Test fun emailLoginLight() = emailLogin(dark = false)

    private fun resetCode(dark: Boolean) {
        val mode = if (dark) "dark" else "light"
        W4cDesktopSnapshots.check(
            "screens/session", "phone-reset-code-$mode", W, CODE_H,
            frame(dark, CODE_H) { ResetCodeStep(rememberTextFieldState("482")) },
            frame(dark, CODE_H) { ResetCodeStep(rememberTextFieldState("4829")) },
        )
    }

    @Test fun loginDark() = login(dark = true)
    @Test fun loginLight() = login(dark = false)
    @Test fun resetCodeDark() = resetCode(dark = true)
    @Test fun resetCodeLight() = resetCode(dark = false)

    /** 숫자만 · 여섯 자까지 · 꼬리표 · 화면 읽기 이름 그대로 · [이동] 이 제출(옛 한 줄 입력칸과 같은 길). */
    @Test
    fun codeCellsKeepDigitsOnlyAndSubmit() = runComposeUiTest {
        val code = TextFieldState()
        var submitted = 0
        setContent { frame(false, CODE_H) { CodeEntryGroup("dawn@aing.example", code, { submitted++ }) }() }
        val field = onNodeWithTag(SessionTags.CODE)
        field.assert(SemanticsMatcher.expectValue(SemanticsProperties.ContentDescription, listOf(PasswordResetText.codeLabel)))
        field.performClick()
        field.performTextInput("12a 3-4")
        waitForIdle()
        assertEquals("1234", code.text.toString())
        field.performTextInput("56789")
        waitForIdle()
        assertEquals("123456", code.text.toString(), "여섯 자까지만 담는다")
        field.performImeAction()
        waitForIdle()
        assertEquals(1, submitted)
    }

    companion object {
        const val W = 390
        const val LOGIN_H = 860
        const val CODE_H = 760
    }
}
