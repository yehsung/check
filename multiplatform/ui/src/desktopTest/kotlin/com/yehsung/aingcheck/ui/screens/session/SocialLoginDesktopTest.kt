// 계약: server-contract.md §13-5(켜는 날부터 구글·애플 단추 + 이메일은 기존 계정 로그인만) · §3-1 complete_profile · WBS WP-16(스냅숏: 단추 있음/없음)
//
// 〔판 10 WP-16〕 데스크톱 오프스크린(java.awt.headless=true):
//  ① 스냅숏(밝음 — W4c 하네스 세 판정). 골든: ui/snapshots/screens/session/desktop/.
//     로그인(social_login=true · 단추 켜짐 — 기준선 = 교환 중이라 단추 꺼짐) · 로그인(social_login=false — 넘긴 단추가 숨는다, 기준선 = 이메일 글자만 다름) ·
//     별명 정하기(기준선 = [만 14세] 체크만 켬).
//  ② 의미: 문이 닫히면 단추 · '이메일 계정은 아래에서' 줄이 없다 / 열리면 단추가 켜져 누르면 부르고, 이메일 칸은 그대로(기존 계정 로그인) · 한 줄 ·
//     별명 화면의 단추 켜짐 · 계정 삭제 화면의 소셜 갈래(비밀번호 칸 대신 재로그인 한 줄).
package com.yehsung.aingcheck.ui.screens.session

import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.runComposeUiTest
import com.yehsung.aingcheck.core.session.signup.SignUpStore
import com.yehsung.aingcheck.core.stores.me.MeText
import com.yehsung.aingcheck.core.stores.me.loadAccountDeletionMethod
import com.yehsung.aingcheck.core.stores.me.canDeleteAccount
import com.yehsung.aingcheck.core.stores.me.deleteSocialAccount
import com.yehsung.aingcheck.core.session.social.SocialReauthOutcome
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.runCurrent
import com.yehsung.aingcheck.core.wire.models.AppBootstrap
import com.yehsung.aingcheck.core.wire.models.ClientReleaseResponse
import com.yehsung.aingcheck.ui.components.CharacterMood
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenArt
import com.yehsung.aingcheck.ui.screens.session.kit.ScreenArt
import com.yehsung.aingcheck.ui.screens.session.kit.brandPortraitPath
import com.yehsung.aingcheck.ui.screens.settingscommon.AccountDeletionScreen
import com.yehsung.aingcheck.ui.screens.settingscommon.AccountDeletionTags
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
class SocialLoginDesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private val kitArt: ScreenArt by lazy {
        ScreenArt.bundledOnly().also { art ->
            runBlocking { for (mood in listOf(CharacterMood.Working, CharacterMood.Plain)) art.bundled.get(brandPortraitPath(mood)) }
        }
    }

    private fun frame(heightDp: Int, content: @Composable () -> Unit): @Composable () -> Unit =
        W4cDesktopSnapshots.frame(false, W, heightDp) { CompositionLocalProvider(LocalScreenArt provides kitArt) { content() } }

    private fun TestScope.signedOut(social: Boolean): ScreenHarness {
        val h = ScreenHarness(this, DemoFixtures(emptyList()))
        h.session.serverGate.applyRelease(
            ClientReleaseResponse(
                status = "ok", platform = "android", minBuild = 1, mode = if (social) "group" else "legacy", gate = "off",
                features = AppBootstrap.Features(groupsUi = social, socialLogin = social),
            ),
        )
        return h
    }

    private val wired = SocialSignInActions(google = {}, apple = {})

    // ---------------------------------------------------------------- ① 스냅숏

    @Test
    fun loginSocialLight() = runTest {
        val h = signedOut(social = true)
        W4cDesktopSnapshots.check(
            "screens/session", "login-social-light", W, LOGIN_H,
            frame(LOGIN_H) { LoginScreen(h.session, {}, {}, {}, email = rememberTextFieldState(""), social = wired) },
            // 음성 기준선: 두 단추 아래 한 줄. 가운데 모음이라 위아래가 반 줄씩 밀린다 — 바뀐 픽셀 상한만 넓힌다.
            frame(LOGIN_H) { LoginScreen(h.session, {}, {}, {}, social = wired, socialNotice = "구글 로그인을 마치지 못했어요") },
            maxChangedFraction = 0.3,
        )
    }

    @Test
    fun loginSocialHiddenLight() = runTest {
        val h = signedOut(social = false)
        W4cDesktopSnapshots.check(
            "screens/session", "login-social-hidden-light", W, LOGIN_H,
            frame(LOGIN_H) { LoginScreen(h.session, {}, {}, {}, email = rememberTextFieldState(""), social = wired) },
            frame(LOGIN_H) { LoginScreen(h.session, {}, {}, {}, email = rememberTextFieldState("dawn@aing.example"), social = wired) },
        )
    }

    @Test
    fun profileCompletionLight() = W4cDesktopSnapshots.check(
        "screens/session", "profile-completion-light", W, PROFILE_H,
        frame(PROFILE_H) { ProfileCompletionContent(rememberTextFieldState("새별명"), null, false, false, null, false, false, {}, {}, {}, {}) },
        frame(PROFILE_H) { ProfileCompletionContent(rememberTextFieldState("새별명"), null, true, false, null, false, false, {}, {}, {}, {}) },
    )

    // ---------------------------------------------------------------- ② 의미

    /** 문이 닫힌 서버: 넘긴 단추도 그리지 않는다(지금 로그인 화면 그대로). */
    @Test
    fun socialGateOffHidesButtons() = runTest {
        val h = signedOut(social = false)
        runComposeUiTest {
            setContent { frame(LOGIN_H) { LoginScreen(h.session, {}, {}, {}, social = wired) }() }
            waitForIdle()
            onNodeWithTag(SocialTags.SLOT).assertDoesNotExist()
            onNodeWithTag(SocialTags.GOOGLE).assertDoesNotExist()
            onNodeWithTag(SessionTags.EMAIL_SIGN_IN).assertDoesNotExist()
            onNodeWithTag(SessionTags.SIGN_UP).assertExists()
            onNodeWithTag(SessionTags.EMAIL).assertExists()
            onNodeWithTag(SessionTags.SIGN_IN).assertExists()
        }
    }

    /**
     * 〔WP-16 검토〕 debug 시험 스위치(socialForced — Android debug 변형만 넘긴다): 문이 닫힌 서버에서도 두 단추 첫 화면이다.
     * 기본값(false)은 위 시험처럼 숨는다 — release 가 넘기는 값이다.
     */
    @Test
    fun forcedSocialShowsButtonsWhileTheGateIsClosed() = runTest {
        val h = signedOut(social = false)
        var google = 0
        runComposeUiTest {
            val forced = androidx.compose.runtime.mutableStateOf(true)
            setContent { frame(LOGIN_H) { LoginScreen(h.session, {}, {}, {}, social = wired.copy(google = { google += 1 }), socialForced = forced.value) }() }
            waitForIdle()
            onNodeWithTag(SocialTags.GOOGLE).assertIsEnabled().performClick()
            assertEquals(1, google)
            onNodeWithTag(SessionTags.EMAIL).assertDoesNotExist()
            forced.value = false
            waitForIdle()
            onNodeWithTag(SessionTags.EMAIL).assertExists()
            onNodeWithTag(SocialTags.SLOT).assertDoesNotExist()
        }
    }

    /** 〔판 20〕 서버 답이 아직 없어도 두 단추가 보인다 — 숨기는 것은 '닫힘' 답뿐이다. 끊긴 까닭은 두 단추 아래, 방금 누른 단추의 실패 글이 있으면 그 글만. */
    @Test
    fun unknownGateShowsTheTwoButtonsAndTheReasonLine() = runTest {
        val h = ScreenHarness(this, DemoFixtures(emptyList()))
        h.session.notice = "다시 로그인 필요"
        runComposeUiTest {
            val notice = androidx.compose.runtime.mutableStateOf<String?>(null)
            setContent { frame(LOGIN_H) { LoginScreen(h.session, {}, {}, {}, social = wired, socialNotice = notice.value) }() }
            waitForIdle()
            onNodeWithTag(SocialTags.GOOGLE).assertExists()
            onNodeWithText("다시 로그인 필요").assertExists()
            notice.value = "애플 로그인을 취소했어요"
            waitForIdle()
            onNodeWithText("애플 로그인을 취소했어요").assertExists()
            onNodeWithText("다시 로그인 필요").assertDoesNotExist()
        }
    }

    /** 문이 열린 서버: 단추 둘과 글 단추 하나뿐(이메일 칸 · 가입하기 없음) · 누르면 부른다 · 한 줄 · 교환 중이면 꺼진다. 준비 중 줄은 없다. */
    @Test
    fun socialGateOnShowsOnlyTheTwoButtonsAndTheEmailLink() = runTest {
        val h = signedOut(social = true)
        var google = 0
        var apple = 0
        runComposeUiTest {
            val actions = androidx.compose.runtime.mutableStateOf(SocialSignInActions(google = { google += 1 }, apple = { apple += 1 }))
            val notice = androidx.compose.runtime.mutableStateOf<String?>(null)
            var email = 0
            setContent { frame(LOGIN_H) { LoginScreen(h.session, {}, {}, {}, social = actions.value, socialNotice = notice.value, onEmailSignIn = { email += 1 }) }() }
            waitForIdle()
            onNodeWithTag(SocialTags.PREPARING).assertDoesNotExist()
            onNodeWithTag(SocialTags.GOOGLE).assertIsEnabled().performClick()
            onNodeWithTag(SocialTags.APPLE).assertIsEnabled().performClick()
            assertEquals(1, google)
            assertEquals(1, apple)
            onNodeWithText(LoginText.firstTime).assertExists()
            for (tag in listOf(SessionTags.EMAIL, SessionTags.PASSWORD, SessionTags.SIGN_IN, SessionTags.SIGN_UP, SessionTags.FORGOT)) {
                onNodeWithTag(tag).assertDoesNotExist()
            }
            onNodeWithTag(SessionTags.EMAIL_SIGN_IN).performClick()
            assertEquals(1, email)
            notice.value = "구글 로그인을 마치지 못했어요 · 다시 시도해 주세요"
            actions.value = actions.value.copy(isBusy = true)
            waitForIdle()
            onNodeWithTag(SocialTags.NOTICE).assertExists()
            onNodeWithTag(SocialTags.GOOGLE).assertIsNotEnabled()
            onNodeWithTag(SocialTags.APPLE).assertIsNotEnabled()
        }
    }

    /** 가입 화면(켜는 날부터)도 이어진 단추 + 한 줄. */
    @Test
    fun signUpSocialShowsNotice() = runTest {
        val store = SignUpStore(signedOut(social = true).session)
        runComposeUiTest {
            setContent { frame(LOGIN_H) { SignUpScreen(store, social = wired, socialNotice = "애플 로그인을 취소했어요") }() }
            waitForIdle()
            onNodeWithTag(SocialTags.GOOGLE).assertIsEnabled()
            onNodeWithText("애플 로그인을 취소했어요").assertExists()
        }
    }

    /** 별명 화면: 별명 · 체크 둘이 다 있어야 [시작하기] 가 켜진다 · 이유 줄 · [로그아웃]. */
    @Test
    fun profileCompletionButtonState(): Unit = runComposeUiTest {
        val age = androidx.compose.runtime.mutableStateOf(false)
        var started = 0
        var signedOut = 0
        setContent {
            frame(PROFILE_H) {
                ProfileCompletionContent(
                    rememberTextFieldState("운영자"), SignUpStore.NameLine("운영자로 오해할 수 있는 별명은 쓸 수 없어요", isError = true),
                    age.value, true, null, false, canSubmit = age.value, { age.value = it }, {}, { started += 1 }, { signedOut += 1 },
                )
            }()
        }
        waitForIdle()
        onNodeWithTag(ProfileCompletionTags.NAME_LINE).assertExists()
        onNodeWithTag(ProfileCompletionTags.START).assertIsNotEnabled()
        onNodeWithTag(com.yehsung.aingcheck.ui.screens.session.SignUpTags.AGE_CHECK).performClick()
        waitForIdle()
        onNodeWithTag(ProfileCompletionTags.START).assertIsEnabled().performClick()
        onNodeWithTag(ProfileCompletionTags.SIGN_OUT).performClick()
        assertEquals(1, started)
        assertEquals(1, signedOut)
    }

    /** 계정 삭제(구글로만 든 계정): 비밀번호 칸 대신 재로그인 한 줄 · 비밀번호 없이 [영구 삭제] 가 켜진다. */
    @Test
    fun accountDeletionSocialBranchHidesThePasswordField() = runTest {
        val h = ScreenHarness(this, DemoFixtures(emptyList()))
        h.override = { r -> if (r.rpcName == "my_account") """{"status":"ok","user_id":"${DemoFixtures.DEMO_USER}","providers":["google"]}""" else null }
        h.signIn()
        advanceUntilIdle()
        val me = h.meStore()
        me.loadAccountDeletionMethod()
        assertTrue(me.canDeleteAccount, "비밀번호 없이 누를 수 있다")
        runComposeUiTest {
            setContent { frame(DELETE_H) { AccountDeletionScreen(me, onDelete = {}, onClose = {}) }() }
            waitForIdle()
            onNodeWithTag(AccountDeletionTags.PASSWORD).assertDoesNotExist()
            onNodeWithTag(AccountDeletionTags.SOCIAL_HELP).assertExists()
            onNodeWithText(MeText.deleteAccountSocialHelp("구글"), substring = true).assertExists()
            onNodeWithTag(AccountDeletionTags.CONFIRM).assertIsEnabled()
        }
    }

    /**
     * 〔11-27 실기기 지적〕 다시 확인할 길을 읽는 동안: 비밀번호 칸 · 소셜 줄 없이 '불러오는 중' 한 줄 · [영구 삭제] 꺼짐(비밀번호를 쳐 놓았어도).
     * 기준선 = 같은 스토어를 읽기 끝으로 그리면 비밀번호 칸이 서고 [영구 삭제] 가 켜진다(시험이 화면을 통째로 막아 초록이 되지 않게).
     */
    @Test
    fun accountDeletionWhileTheMethodLoadsShowsNeitherPath() = runTest {
        val h = ScreenHarness(this, DemoFixtures(emptyList()))
        h.signIn()
        advanceUntilIdle()
        val me = h.meStore()
        me.accountDeletionPassword = "typed"
        runComposeUiTest {
            setContent { frame(DELETE_H) { AccountDeletionScreen(me, onDelete = {}, onClose = {}, methodLoading = true) }() }
            waitForIdle()
            onNodeWithTag(AccountDeletionTags.METHOD_LOADING).assertExists()
            onNodeWithText(MeText.loading).assertExists()
            onNodeWithTag(AccountDeletionTags.PASSWORD).assertDoesNotExist()
            onNodeWithTag(AccountDeletionTags.SOCIAL_HELP).assertDoesNotExist()
            onNodeWithTag(AccountDeletionTags.CONFIRM).assertIsNotEnabled()
        }
        // 화면이 닫히면 비밀번호를 비운다(accountDeletionDidDisappear) — 기준선은 다시 친다.
        me.accountDeletionPassword = "typed"
        runComposeUiTest {
            setContent { frame(DELETE_H) { AccountDeletionScreen(me, onDelete = {}, onClose = {}, methodLoading = false) }() }
            waitForIdle()
            onNodeWithTag(AccountDeletionTags.METHOD_LOADING).assertDoesNotExist()
            onNodeWithTag(AccountDeletionTags.PASSWORD).assertExists()
            onNodeWithTag(AccountDeletionTags.CONFIRM).assertIsEnabled()
        }
    }

    /** 〔권고안 ③〕 구글 다시 확인이 도는 동안 ✕ 는 켜져 있고, 누르면 다시 확인을 그만두게 한 뒤 닫는다(아이폰 31765aef 와 같다). */
    @Test
    fun accountDeletionCloseStaysEnabledWhileReauthenticating() = runTest {
        val h = ScreenHarness(this, DemoFixtures(emptyList()))
        h.override = { r -> if (r.rpcName == "my_account") """{"status":"ok","user_id":"${DemoFixtures.DEMO_USER}","providers":["google"]}""" else null }
        h.signIn()
        advanceUntilIdle()
        val me = h.meStore()
        me.loadAccountDeletionMethod()
        val window = CompletableDeferred<SocialReauthOutcome>()
        var cancels = 0
        backgroundScope.launch { me.deleteSocialAccount({ window.await() }, { cancels += 1; window.complete(SocialReauthOutcome.Cancelled) }) }
        runCurrent()
        assertTrue(me.isDeletingAccount && me.isReauthenticatingForDeletion)
        var closed = 0
        runComposeUiTest {
            setContent { frame(DELETE_H) { AccountDeletionScreen(me, onDelete = {}, onClose = { closed += 1 }) }() }
            waitForIdle()
            onNodeWithTag(AccountDeletionTags.CONFIRM).assertIsNotEnabled()
            onNodeWithTag(AccountDeletionTags.CLOSE).assertIsEnabled().performClick()
        }
        assertEquals(1, cancels)
        assertEquals(1, closed)
        runCurrent()
        assertTrue(!me.isDeletingAccount && !me.isReauthenticatingForDeletion)
    }

    companion object {
        const val W = 380
        const val LOGIN_H = 860
        const val PROFILE_H = 820
        const val DELETE_H = 900
    }
}
