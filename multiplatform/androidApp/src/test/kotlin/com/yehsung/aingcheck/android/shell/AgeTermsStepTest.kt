// 원본: Sources/CheckMobileKit/Groups/GroupConsentViews.swift @ f31542cf(ios-1020-restructure) — under14 단계 [로그아웃] · [계정 삭제](시트로 MeAccountDeletionSheet) · [돌아가기]
// 〔대표 #d_OmMkwSxy2YaR〕 온보딩 문의 한 번 확인 단계(AgeTermsStep)를 Robolectric 위 Compose 로 띄워 배선을 잰다:
//  - ask 에서 [만 14세가 안 됐어요] → under14(막는 화면). 체크 단계의 시스템 뒤로는 지금처럼 시스템 몫(화면이 먹지 않는다) · under14 의 뒤로 = [돌아가기].
//  - [로그아웃] 은 넘긴 로그아웃을 한 번 부른다(셸은 MeStore.signOut — 보통 로그아웃).
//  - [계정 삭제] 는 **지금 있는 계정 삭제 화면**(AccountDeletionRouteScreen — ✕ · 비밀번호 칸 · [영구 삭제])을 연다. ✕ · 시스템 뒤로는 under14 단계로 돌아온다.
//  - 처음부터 끝까지 confirm_age 는 한 번도 나가지 않는다(서버 age_confirmed 가 false 로 남아 다시 로그인하면 확인 화면이 다시 선다).
package com.yehsung.aingcheck.android.shell

import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.core.app.ActivityScenario
import com.yehsung.aingcheck.android.screens.account.AndroidAccountCleanup
import com.yehsung.aingcheck.core.foundation.identity.ClientIdentity
import com.yehsung.aingcheck.core.foundation.identity.ClientPlatform
import com.yehsung.aingcheck.core.foundation.platform.InstallationIdentity
import com.yehsung.aingcheck.core.foundation.platform.KeyValueStore
import com.yehsung.aingcheck.core.foundation.platform.SingleInstanceGuard
import com.yehsung.aingcheck.core.net.SupabaseWorkService
import com.yehsung.aingcheck.core.rules.text.RulesWireTextRules
import com.yehsung.aingcheck.core.session.SessionStore
import com.yehsung.aingcheck.core.session.app.AppInfo
import com.yehsung.aingcheck.core.session.app.SessionClock
import com.yehsung.aingcheck.core.session.onboarding.AgeTermsConfirmStore
import com.yehsung.aingcheck.core.session.onboarding.AgeTermsText
import com.yehsung.aingcheck.core.stores.me.DrawableCharacterSource
import com.yehsung.aingcheck.core.stores.me.MeContext
import com.yehsung.aingcheck.core.stores.me.MeStore
import com.yehsung.aingcheck.core.wire.SupabaseSession
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.vault.InMemoryTokenVault
import com.yehsung.aingcheck.ui.screens.session.AgeTermsTags
import com.yehsung.aingcheck.ui.screens.settingscommon.AccountDeletionTags
import com.yehsung.aingcheck.ui.theme.AingTheme
import io.ktor.client.HttpClient
import io.ktor.client.engine.mock.MockEngine
import io.ktor.client.engine.mock.respond
import io.ktor.http.HttpHeaders
import io.ktor.http.HttpStatusCode
import io.ktor.http.headersOf
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.util.concurrent.CopyOnWriteArrayList

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = "w400dp-h900dp-xhdpi")
class AgeTermsStepTest {
    @get:Rule
    val compose = createEmptyComposeRule()

    private val me = "d0000000-0000-4000-8000-000000000001"
    private val version = "2026-12-01"
    private val rpcs = CopyOnWriteArrayList<String>()
    private var signOuts = 0

    private class Prefs : KeyValueStore {
        val values = HashMap<String, Any>()
        override fun getString(key: String): String? = values[key] as? String
        override fun putString(key: String, value: String) { values[key] = value }
        override fun getLong(key: String): Long? = values[key] as? Long
        override fun putLong(key: String, value: Long) { values[key] = value }
        override fun getBoolean(key: String): Boolean? = values[key] as? Boolean
        override fun putBoolean(key: String, value: Boolean) { values[key] = value }
        override fun remove(key: String) { values.remove(key) }
    }

    /** group · age_confirmed=false 계정(확인 화면이 설 조건). 나머지는 404 — 삭제 화면의 재인증 길 읽기(my_account)도 없음으로 접힌다. */
    private fun session(): SessionStore {
        val unconfirmed = ServerModeFixtures.appBootstrapGroup.replace("\"age_confirmed\":true", "\"age_confirmed\":false")
        val engine = MockEngine { request ->
            val path = request.url.encodedPath
            if (path.startsWith("/rest/v1/rpc/")) rpcs += path.removePrefix("/rest/v1/rpc/")
            fun json(text: String, status: Int = 200) = respond(text, HttpStatusCode.fromValue(status), headersOf(HttpHeaders.ContentType, "application/json"))
            when (path) {
                "/rest/v1/rpc/app_bootstrap" -> json(unconfirmed)
                "/rest/v1/memberships" -> json("[]")
                else -> json("""{"code":"PGRST202","message":"no fixture"}""", 404)
            }
        }
        return SessionStore(
            service = SupabaseWorkService(
                projectURL = "https://golden.invalid",
                anonKey = "stub",
                client = HttpClient(engine) { SupabaseWorkService.clientConfig(this) },
                clock = { SessionClock.demoInstant },
                text = RulesWireTextRules,
                newUUIDString = { "ABCDEF12-0000-4000-8000-000000000000" },
            ),
            vault = InMemoryTokenVault(),
            prefs = Prefs(),
            appInfo = AppInfo(ClientIdentity(ClientPlatform.ANDROID, 1, "0.1.0"), "Android 16"),
            installationIdentity = object : InstallationIdentity {
                override fun installationId(): String = "11111111-2222-4333-8444-555555555555"
            },
            clock = SessionClock.fixed(SessionClock.demoInstant),
            instanceGuard = object : SingleInstanceGuard {
                override fun tryAcquire(): Boolean = true
                override fun release() {}
            },
            parentScope = CoroutineScope(SupervisorJob() + Dispatchers.Unconfined),
        )
    }

    private val cleanup = object : AndroidAccountCleanup {
        override fun cancelNotifications() = Unit
        override suspend fun deletePushToken() = Unit
        override suspend fun refreshWidgets() = Unit
    }

    private fun ActivityScenario<ComponentActivity>.back() {
        onActivity { it.onBackPressedDispatcher.onBackPressed() }
        compose.waitForIdle()
    }

    private fun ActivityScenario<ComponentActivity>.screenOwnsBack(): Boolean {
        var owns = false
        onActivity { owns = it.onBackPressedDispatcher.hasEnabledCallbacks() }
        return owns
    }

    private fun click(tag: String) {
        compose.onNodeWithTag(tag).performScrollTo().performClick()
        compose.waitForIdle()
    }

    @Test
    fun under14StageSignsOutOrOpensTheExistingDeletionScreen() {
        val session = session()
        session.adoptSignedInSession(SupabaseSession("access", "refresh", me), "kid@example.invalid")
        val confirm = AgeTermsConfirmStore(session)
        val store = MeStore(MeContext(session), CoroutineScope(SupervisorJob() + Dispatchers.Unconfined), DrawableCharacterSource.of(setOf("aing")))
        val scenario = ActivityScenario.launch(ComponentActivity::class.java)
        scenario.onActivity {
            it.setContent { AingTheme(dark = false) { AgeTermsStep(confirm, version, store, cleanup, onSignOut = { signOuts += 1 }) } }
        }
        compose.waitForIdle()
        scenario.use {
            // ask — [확인] · [만 14세가 안 됐어요]. 체크 단계의 뒤로는 시스템 몫(지금처럼).
            compose.onNodeWithTag(AgeTermsTags.CONFIRM).assertExists()
            compose.onNodeWithTag(AgeTermsTags.UNDER14).assertExists()
            assertFalse("체크 단계에서 화면이 뒤로를 먹는다", it.screenOwnsBack())

            click(AgeTermsTags.UNDER14)
            assertEquals(AgeTermsConfirmStore.Stage.under14, confirm.stage(version))
            compose.onNodeWithTag(AgeTermsTags.UNDER14_STAGE).assertExists()
            compose.onNodeWithText(AgeTermsText.under14Title).assertExists()
            compose.onNodeWithTag(AgeTermsTags.CONFIRM).assertDoesNotExist()
            assertTrue("막는 화면의 뒤로가 앱을 닫는다 — [돌아가기]여야 한다", it.screenOwnsBack())
            it.back()
            assertEquals(AgeTermsConfirmStore.Stage.ask, confirm.stage(version))
            compose.onNodeWithTag(AgeTermsTags.CONFIRM).assertExists()

            // [로그아웃] — 넘긴 보통 로그아웃 한 번.
            click(AgeTermsTags.UNDER14)
            click(AgeTermsTags.SIGN_OUT)
            assertEquals(1, signOuts)

            // [계정 삭제] — 지금 있는 계정 삭제 화면. ✕ 는 막는 화면으로 돌아온다.
            click(AgeTermsTags.DELETE_ACCOUNT)
            compose.onNodeWithTag(AccountDeletionTags.CLOSE).assertExists()
            compose.onNodeWithTag(AccountDeletionTags.CONFIRM).assertExists()
            compose.onNodeWithTag(AgeTermsTags.UNDER14_STAGE).assertDoesNotExist()
            compose.onNodeWithTag(AccountDeletionTags.CLOSE).performClick()
            compose.waitForIdle()
            compose.onNodeWithTag(AgeTermsTags.UNDER14_STAGE).assertExists()
            compose.onNodeWithTag(AccountDeletionTags.CONFIRM).assertDoesNotExist()
            // 시스템 뒤로도 삭제 화면만 닫는다(막는 화면 그대로).
            click(AgeTermsTags.DELETE_ACCOUNT)
            compose.onNodeWithTag(AccountDeletionTags.CONFIRM).assertExists()
            it.back()
            compose.onNodeWithTag(AgeTermsTags.UNDER14_STAGE).assertExists()
            assertEquals(AgeTermsConfirmStore.Stage.under14, confirm.stage(version))

            // [돌아가기] — 체크 단계로.
            click(AgeTermsTags.BACK)
            assertEquals(AgeTermsConfirmStore.Stage.ask, confirm.stage(version))
            compose.onNodeWithTag(AgeTermsTags.CONFIRM).assertExists()
        }
        assertEquals(1, signOuts)
        assertFalse("만 14세 미만 길이 confirm_age 를 불렀다: $rpcs", rpcs.contains("confirm_age"))
    }
}
