// 계약: server-contract.md §3-1 · §13-5(새 가입은 구글·애플로만) · §13-7 · WBS WP-04(UI 스냅숏: 가입 legacy/group · 나이 확인 · 정지 띠) · layout-B.md
//
// 〔판 10 WP-04〕 데스크톱 오프스크린(java.awt.headless=true) 두 갈래:
//  ① 스냅숏(밝음 — W4c 하네스의 세 판정: 세 번 그려 같다 · 골든과 같다 · 한 군데 다른 기준선은 다르다). 골든: ui/snapshots/screens/session/desktop/.
//     가입(이메일 — 켜기 전) · 가입(구글·애플 자리 — 켜는 날부터) · 한 번 확인(ask · '만 14세가 안 됐어요' 단계) · 정지 띠.
//  ② 화면 문 의미 시험: social_login=false → 이메일 가입 칸 + 두 체크 + 초대 코드, 센터 · 팀 만들기 전환 · '그룹을 만들려면…' 줄 없음 /
//     true → 구글·애플 단추 자리만(꺼진 단추 + 준비 중 한 줄) · 이메일 칸 · 주 단추 없음 · [로그인으로 돌아가기]. 서버 문이 바뀌면 화면이 따라 바뀐다.
//  ③ 〔대표 #d_OmMkwSxy2YaR〕 한 번 확인의 '만 14세가 안 됐어요'(아이폰 GroupConsentViews.swift @ f31542cf): ask → under14 → [돌아가기] →
//     ask · [로그아웃] · [계정 삭제] 는 넘긴 콜백을 한 번씩 · 어느 단추도 confirm_age 를 부르지 않는다 · 화면 글자 = 아이폰 정본.
package com.yehsung.aingcheck.ui.screens.session

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.session.onboarding.AgeTermsConfirmStore
import com.yehsung.aingcheck.core.session.onboarding.AgeTermsText
import com.yehsung.aingcheck.core.session.signup.SignUpStore
import com.yehsung.aingcheck.core.session.signup.SignUpText
import com.yehsung.aingcheck.core.wire.models.AppBootstrap
import com.yehsung.aingcheck.core.wire.models.ClientReleaseResponse
import com.yehsung.aingcheck.core.wire.models.Suspension
import com.yehsung.aingcheck.ui.components.CharacterMood
import com.yehsung.aingcheck.ui.components.SuspendedBanner
import com.yehsung.aingcheck.ui.components.SuspendedBannerTags
import com.yehsung.aingcheck.ui.components.SuspendedBannerText
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenArt
import com.yehsung.aingcheck.ui.screens.session.kit.ScreenArt
import com.yehsung.aingcheck.ui.screens.session.kit.brandPortraitPath
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.theme.AingTheme
import androidx.compose.foundation.background
import androidx.compose.ui.graphics.Color
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals

@OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
class SessionV10DesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    /** 로그인 머리 아잉 초상을 미리 읽어 둔 그림 창구(첫 장부터 그림이 서게 — 비동기 디코드가 캡처와 겨루지 않게). */
    private val kitArt: ScreenArt by lazy {
        ScreenArt.bundledOnly().also { art ->
            runBlocking { for (mood in listOf(CharacterMood.Working, CharacterMood.Plain)) art.bundled.get(brandPortraitPath(mood)) }
        }
    }

    private fun frame(heightDp: Int, content: @Composable () -> Unit): @Composable () -> Unit =
        W4cDesktopSnapshots.frame(false, W, heightDp) { CompositionLocalProvider(LocalScreenArt provides kitArt) { content() } }

    /** 로그아웃 세션(스텁 서버 — 요청은 픽스처 없음 = 404). [social] 은 로그인 전 서버 문 `features.social_login`. */
    private fun TestScope.signedOut(social: Boolean, mode: String = if (social) "group" else "legacy"): ScreenHarness {
        val h = ScreenHarness(this, DemoFixtures(emptyList()))
        h.session.serverGate.applyRelease(release(social, mode))
        return h
    }

    private fun release(social: Boolean, mode: String) = ClientReleaseResponse(
        status = "ok", platform = "android", minBuild = 1, mode = mode, gate = "off",
        features = AppBootstrap.Features(groupsUi = mode == "group", socialLogin = social),
    )

    // ---------------------------------------------------------------- ① 스냅숏

    /** 가입 — 이메일(켜기 전): 별명 · 이메일 · 비밀번호 · 두 체크 · 두 링크 · 초대 코드(선택) · 가입 단추. 기준선 = [만 14세] 하나만 체크. */
    @Test
    fun signUpEmailLight() = runTest {
        val plain = SignUpStore(signedOut(social = false).session)
        val aged = SignUpStore(signedOut(social = false).session).also { it.ageConfirmed.value = true }
        W4cDesktopSnapshots.check(
            "screens/session", "signup-email-light", W, SIGNUP_H,
            frame(SIGNUP_H) { SignUpScreen(plain) },
            frame(SIGNUP_H) { SignUpScreen(aged) },
        )
    }

    /**
     * 가입 — 구글·애플(켜는 날부터): 꺼진 단추 둘 · 준비 중 한 줄 · 이메일 계정 안내. 기준선 = [로그인으로 돌아가기] 단추가 없는 판.
     * 화면이 세로 가운데 모음이라 단추 한 줄이 빠지면 위 내용이 반 줄씩 내려온다 — 바뀐 픽셀 상한을 3할로 넓힌다(한 군데 차이는 그대로 잰다).
     */
    @Test
    fun signUpSocialLight() = runTest {
        val store = SignUpStore(signedOut(social = true).session)
        W4cDesktopSnapshots.check(
            "screens/session", "signup-social-light", W, SOCIAL_H,
            frame(SOCIAL_H) { SignUpScreen(store, onBackToLogin = {}) },
            frame(SOCIAL_H) { SignUpScreen(store) },
            maxChangedFraction = 0.3,
        )
    }

    /** 한 번 확인(group · 만 14세 + 약관 판) ask 단계: 제목 · 체크 둘 · 두 링크 · 작은 글 · [확인] · [만 14세가 안 됐어요]. 기준선 = [만 14세] 체크만 켠 판. */
    @Test
    fun ageTermsConfirmLight() = W4cDesktopSnapshots.check(
        "screens/session", "age-terms-confirm-light", W, CONFIRM_H,
        frame(CONFIRM_H) { AgeTermsConfirmContent(false, false, null, false, {}, {}, {}, {}) },
        frame(CONFIRM_H) { AgeTermsConfirmContent(true, false, null, false, {}, {}, {}, {}) },
    )

    /**
     * '만 14세가 안 됐어요' 단계(막는 화면 — 같은 전체 화면 · 닫을 수 없음): 기호 · 제목 · 본문 · [로그아웃] [계정 삭제] [돌아가기].
     * 이 단계에는 바뀌는 값이 없어 기준선은 같은 장면의 왼쪽 위 빈 자리에 작은 점 하나를 얹은 판(한 군데만 다르다).
     */
    @Test
    fun ageTermsUnder14Light() = W4cDesktopSnapshots.check(
        "screens/session", "age-terms-under14-light", W, CONFIRM_H,
        frame(CONFIRM_H) { AgeTermsUnder14Content({}, {}, {}) },
        frame(CONFIRM_H) {
            Box {
                AgeTermsUnder14Content({}, {}, {})
                Box(Modifier.padding(8.dp).size(16.dp).background(Color(0xFFFF3B30)))
            }
        },
    )

    /** 정지 띠(지금 · 나 탭 위 — 그룹 화면 문이 열린 group 글자). 기준선 = 끝나는 날이 없는 정지(언제까지 줄만 다르다 — 이유 두 글자 차이는 굵은 대조 칸보다 작다). */
    @Test
    fun suspendedBannerLight() = W4cDesktopSnapshots.check(
        "screens/session", "suspended-banner-light", W, BANNER_H,
        frame(BANNER_H) { Box(Modifier.padding(16.dp)) { SuspendedBanner(Suspension("2026-12-03T05:00:00+00:00", "욕설"), groupWording = true) } },
        frame(BANNER_H) { Box(Modifier.padding(16.dp)) { SuspendedBanner(Suspension(null, "욕설"), groupWording = true) } },
    )

    // ---------------------------------------------------------------- ② 화면 문 의미

    /** social_login=false: 이메일 가입 칸 + 두 체크 + 두 링크 + 초대 코드. 센터 · 팀 만들기 전환 · 소셜 단추 · '그룹을 만들려면' 줄 없음. 두 체크를 켜야 단추가 켜진다. */
    @Test
    fun emailGateShowsAccountFormOnly() = runTest {
        val store = SignUpStore(signedOut(social = false).session)
        runComposeUiTest {
            setContent { frame(SIGNUP_H) { SignUpScreen(store) }() }
            waitForIdle()
            for (tag in listOf(SignUpTags.DISPLAY_NAME, SignUpTags.EMAIL, SignUpTags.PASSWORD, SignUpTags.AGE_CHECK, SignUpTags.TERMS_CHECK,
                SignUpTags.TERMS_LINK, SignUpTags.PRIVACY_LINK, TeamTags.TEAM_CODE)) {
                onNodeWithTag(tag).assertExists()
            }
            onNodeWithTag(SocialTags.SLOT).assertDoesNotExist()
            onNodeWithTag(SocialTags.GOOGLE).assertDoesNotExist()
            onNodeWithText("소속 센터").assertDoesNotExist()
            onNodeWithText(SignUpText.switchToCreate).assertDoesNotExist()
            onNodeWithText("그룹을 만들려면", substring = true).assertDoesNotExist()
            // 〔WP-19〕 legacy(켜기 전)는 판 9 낱말 '팀 코드'(DV-09).
            onNodeWithText(SignUpText.inviteCodeHelpText(group = false)).assertExists()
            onNodeWithText(SignUpText.inviteCodeHelp).assertDoesNotExist()
            onNodeWithTag(SessionTags.PRIMARY).performScrollTo().assertIsNotEnabled()
            onNodeWithTag(SignUpTags.AGE_CHECK).performClick()
            onNodeWithTag(SignUpTags.TERMS_CHECK).performClick()
            waitForIdle()
            assertEquals(true, store.ageConfirmed.value)
            assertEquals(true, store.termsAgreed.value)
            onNodeWithTag(SessionTags.PRIMARY).assertIsEnabled()
        }
    }

    /**
     * social_login=true: 구글·애플 단추 자리만 — 이메일 칸 · 체크 · 주 단추 없음. 동작을 넘기지 않은 조립(Windows)은 단추가 꺼져 있고 '준비하고 있어요' 한 줄.
     * 동작을 넘기면(WP-16) 켜지고 누르면 부른다. [로그인으로 돌아가기]는 넘긴 콜백을 부른다.
     */
    @Test
    fun socialGateShowsOnlySocialSlot() = runTest {
        val store = SignUpStore(signedOut(social = true).session)
        var back = 0
        var google = 0
        runComposeUiTest {
            val actions = mutableStateOf(SocialSignInActions.None)
            setContent { frame(SOCIAL_H) { SignUpScreen(store, social = actions.value, onBackToLogin = { back += 1 }) }() }
            waitForIdle()
            onNodeWithTag(SocialTags.SLOT).assertExists()
            onNodeWithTag(SocialTags.GOOGLE).assertIsNotEnabled()
            onNodeWithTag(SocialTags.APPLE).assertIsNotEnabled()
            onNodeWithTag(SocialTags.PREPARING).assertExists()
            for (tag in listOf(SignUpTags.DISPLAY_NAME, SignUpTags.EMAIL, SignUpTags.PASSWORD, SignUpTags.AGE_CHECK, SignUpTags.TERMS_CHECK,
                TeamTags.TEAM_CODE, SessionTags.PRIMARY)) {
                onNodeWithTag(tag).assertDoesNotExist()
            }
            onNodeWithText(SignUpText.existingEmailHelp).assertExists()
            onNodeWithText("그룹을 만들려면", substring = true).assertDoesNotExist()
            onNodeWithTag(SignUpTags.BACK_TO_LOGIN).performClick()
            assertEquals(1, back)

            actions.value = SocialSignInActions(google = { google += 1 }, apple = {})
            waitForIdle()
            onNodeWithTag(SocialTags.PREPARING).assertDoesNotExist()
            onNodeWithTag(SocialTags.GOOGLE).assertIsEnabled().performClick()
            onNodeWithTag(SocialTags.APPLE).assertIsEnabled()
            assertEquals(1, google)
        }
    }

    /** 서버 문이 화면이 떠 있는 동안 바뀌면(켜는 날 app_config 신호 · 되돌리기) 화면이 따라 바뀐다. */
    @Test
    fun gateFlipRedrawsScreen() = runTest {
        val h = signedOut(social = false)
        val store = SignUpStore(h.session)
        runComposeUiTest {
            setContent { frame(SOCIAL_H) { SignUpScreen(store) }() }
            waitForIdle()
            onNodeWithTag(SignUpTags.EMAIL).assertExists()
            h.session.serverGate.applyRelease(release(social = true, mode = "group"))
            waitForIdle()
            onNodeWithTag(SignUpTags.EMAIL).assertDoesNotExist()
            onNodeWithTag(SocialTags.SLOT).assertExists()
            onNodeWithText(SignUpText.subtitleSocial).assertExists()
            h.session.serverGate.applyRelease(release(social = false, mode = "legacy"))
            waitForIdle()
            onNodeWithTag(SignUpTags.EMAIL).assertExists()
        }
    }

    /** 정지 띠: 제목 · 언제까지(KST) · 이유 · 쉬는 것 한 줄. */
    @Test
    fun suspendedBannerSemantics(): Unit = runComposeUiTest {
        setContent { frame(BANNER_H) { SuspendedBanner(Suspension("2026-12-03T05:00:00+00:00", "욕설")) }() }
        waitForIdle()
        onNodeWithTag(SuspendedBannerTags.BANNER, useUnmergedTree = true).assertExists()
        onNodeWithText("12월 3일 14:00까지 · 이유: 욕설", useUnmergedTree = true).assertExists()
        // 〔WP-19〕 기본(legacy — 그룹 화면 문 닫힘)은 '그룹' 낱말 없이(DV-09).
        onNodeWithText(SuspendedBannerText.scopeLegacy, useUnmergedTree = true).assertExists()
        onNodeWithText(SuspendedBannerText.scope, useUnmergedTree = true).assertDoesNotExist()
    }

    // ---------------------------------------------------------------- ③ '만 14세가 안 됐어요'

    /** group · age_confirmed=false 계정으로 로그인한 세션(확인 화면이 설 조건). */
    private fun TestScope.unconfirmed(): ScreenHarness {
        val h = ScreenHarness(this, DemoFixtures(emptyList()))
        h.serverMode = TestServerMode.group
        val body = ServerModeFixtures.appBootstrapGroup.replace("\"age_confirmed\":true", "\"age_confirmed\":false")
        check(body != ServerModeFixtures.appBootstrapGroup) { "시험 조립: age_confirmed 를 못 바꿨다" }
        h.override = { req -> if (req.rpcName == "app_bootstrap") body else null }
        h.signIn()
        advanceUntilIdle()
        return h
    }

    /**
     * ask → [만 14세가 안 됐어요] → under14(제목 · 본문 · 세 단추 — 체크 · [확인] 은 없다) → [로그아웃] · [계정 삭제] 는 넘긴 콜백을 한 번씩 →
     * [돌아가기] → ask(체크는 남는다). 처음부터 끝까지 confirm_age 0회. 글자는 아이폰 정본.
     */
    @Test
    fun under14StageFlow() = runTest {
        val h = unconfirmed()
        val store = AgeTermsConfirmStore(h.session)
        val version = store.pendingTermsVersion()
        assertEquals("2026-12-01", version, "시험 조립: 확인 화면이 설 계정")
        var signOuts = 0
        var deletes = 0
        runComposeUiTest {
            setContent { frame(CONFIRM_H) { AgeTermsConfirmScreen(store, version!!, onSignOut = { signOuts += 1 }, onDeleteAccount = { deletes += 1 }) }() }
            waitForIdle()
            for (text in listOf(AgeTermsText.title, AgeTermsText.ageCheck, AgeTermsText.termsCheck, AgeTermsText.defaultNote, AgeTermsText.confirm, AgeTermsText.under14)) {
                onNodeWithText(text, useUnmergedTree = true).assertExists()
            }
            onNodeWithTag(SignUpTags.AGE_CHECK).performClick()
            waitForIdle()
            onNodeWithTag(AgeTermsTags.UNDER14).performScrollTo().performClick()
            waitForIdle()
            assertEquals(AgeTermsConfirmStore.Stage.under14, store.stage(version))
            onNodeWithTag(AgeTermsTags.UNDER14_STAGE).assertExists()
            for (text in listOf(AgeTermsText.under14Title, AgeTermsText.under14Body, AgeTermsText.signOut, AgeTermsText.deleteAccount, AgeTermsText.back)) {
                onNodeWithText(text, useUnmergedTree = true).assertExists()
            }
            for (tag in listOf(AgeTermsTags.CONFIRM, AgeTermsTags.UNDER14, SignUpTags.AGE_CHECK, SignUpTags.TERMS_CHECK)) onNodeWithTag(tag).assertDoesNotExist()
            onNodeWithTag(AgeTermsTags.SIGN_OUT).performScrollTo().performClick()
            onNodeWithTag(AgeTermsTags.DELETE_ACCOUNT).performScrollTo().performClick()
            waitForIdle()
            assertEquals(1, signOuts)
            assertEquals(1, deletes)
            onNodeWithTag(AgeTermsTags.UNDER14_STAGE).assertExists()
            onNodeWithTag(AgeTermsTags.BACK).performScrollTo().performClick()
            waitForIdle()
            assertEquals(AgeTermsConfirmStore.Stage.ask, store.stage(version))
            onNodeWithTag(AgeTermsTags.UNDER14_STAGE).assertDoesNotExist()
            onNodeWithTag(AgeTermsTags.CONFIRM).assertExists()
            assertEquals(true, store.ageConfirmed.value)
        }
        advanceUntilIdle()
        assertEquals(0, h.requests.count { it.rpcName == "confirm_age" }, "만 14세 미만 길이 confirm_age 를 불렀다")
        assertEquals(version, store.pendingTermsVersion(), "확인 화면이 내려갔다")
    }

    companion object {
        const val W = 380
        const val SIGNUP_H = 1060
        const val SOCIAL_H = 760
        const val CONFIRM_H = 700
        const val BANNER_H = 130
    }
}
