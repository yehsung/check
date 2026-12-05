// 〔판 13 · 아이폰 1.0.23 과 맞춤〕 '사진 지우기'(기본 캐릭터로 되돌리기) 기기 확인(에뮬레이터 — 창 없이 띄운 것).
// 12-01 전에 올린 옛 경로 사진(`avatars/<uid>.jpg`)은 켜는 날부터 앱이 지울 권한이 없어 Storage 가 not_found 로 답하지만 파일은 공개 주소에
// 남는다. 전에는 그 not_found 를 '없다'로 읽어 "기본 캐릭터로 되돌렸어요"라고 말했다(거짓 성공). 이제 공개 주소를 한 번 더 보고(HEAD)
// 남았으면 '사진 파일이 아직 남아 있어요'라고 말한다(아이폰 새 판과 같은 문장). 공개 주소에도 없으면 그대로 "되돌렸어요".
// 조립 셸(AingShell → NavGraph — 앱과 같은 길)을 기기 스텁 서버(소켓 0 · 운영 호출 없음)에 잇는다. 찍은 PNG 는 앱 외부 파일 폴더 evidence/ 에 둔다.
package com.yehsung.aingcheck.android.screens.me

import android.graphics.Bitmap
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasScrollAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.android.app.AssembledStubApp
import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.android.routing.RouteRequest
import com.yehsung.aingcheck.android.screens.messages.StubCall
import com.yehsung.aingcheck.android.screens.messages.StubPeople
import com.yehsung.aingcheck.android.screens.now.NowTags
import com.yehsung.aingcheck.android.shell.AingShell
import com.yehsung.aingcheck.android.shell.ShellPhases
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.ui.screens.me.ProfileTags
import com.yehsung.aingcheck.ui.screens.session.SessionTags
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.flow.receiveAsFlow
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

@RunWith(AndroidJUnit4::class)
class AvatarRemovalDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()
    private var app: AssembledStubApp? = null

    @After
    fun tearDown() {
        instrumentation.runOnMainSync { app?.close() }
    }

    @Test
    fun legacyPhotoLeftOnThePublicAddressSaysSo() {
        val a = signIn(legacyStillPublic = true)
        removePhoto()
        compose.waitUntil(20_000) { noticeIs("사진 파일이 아직 남아 있어요. 잠시 후 다시 시도해 주세요") }
        settle()
        shot("avatar-remove-legacy-left")
        val heads = a.server.calls.filter { it.method == "HEAD" }
        assertEquals("공개 주소를 한 번 본다", listOf("/storage/v1/object/public/avatars/${StubPeople.ME}.jpg"), heads.map { it.path })
        assertEquals("표는 비운다(화면은 기본 캐릭터로)", 1, a.server.calls.count { it.method == "PATCH" && it.path == "/rest/v1/profiles" })
    }

    @Test
    fun legacyPhotoGoneFromThePublicAddressSaysRemoved() {
        signIn(legacyStillPublic = false)
        removePhoto()
        compose.waitUntil(20_000) { noticeIs("기본 캐릭터로 되돌렸어요") }
        settle()
        shot("avatar-remove-legacy-gone")
    }

    // ---------------------------------------------------------------- 조립

    private fun routes(legacyStillPublic: Boolean): (StubCall) -> Pair<Int, String>? = { call ->
        val legacyPath = "/storage/v1/object/avatars/${StubPeople.ME}.jpg"
        when {
            // 켜는 날 뒤의 사진 길이 열린 서버(나머지 문은 닫힌 legacy 화면 — 이 장면은 프로필 사진만 본다).
            call.rpc == ServerModeFixtures.APP_BOOTSTRAP ->
                200 to ServerModeFixtures.appBootstrapLegacy.replace("\"avatar_folder\":false", "\"avatar_folder\":true")
            call.method == "GET" && call.path == "/rest/v1/profiles" -> 200 to """[{"avatar_url":"$LEGACY_URL"}]"""
            call.method == "PATCH" && call.path == "/rest/v1/profiles" -> 204 to ""
            // 정책이 그 파일을 못 보게 해서 not_found(운영 Storage 본문 모양 — HTTP 400).
            call.method == "DELETE" && call.path == legacyPath -> 400 to """{"statusCode":"404","error":"not_found","message":"Object not found"}"""
            call.method == "HEAD" && call.path == "/storage/v1/object/public/avatars/${StubPeople.ME}.jpg" ->
                if (legacyStillPublic) 200 to "" else 400 to ""
            else -> null
        }
    }

    private fun signIn(legacyStillPublic: Boolean): AssembledStubApp {
        val a = AssembledStubApp(instrumentation.targetContext.filesDir, duelsEnabled = false, extra = routes(legacyStillPublic))
        app = a
        compose.setContent {
            AingTheme(dark = false) {
                CompositionLocalProvider(LocalScreenTicking provides false) {
                    val phase by a.phone.session.phaseFlow.collectAsState()
                    val flow = remember { a.requests.receiveAsFlow() }
                    AingShell(ShellPhases.of(phase), flow, onVisibleRoute = {}, onAccept = {}, app = a.screens)
                }
            }
        }
        instrumentation.runOnMainSync { a.phone.start() }
        waitFor(SessionTags.LOGIN_SCREEN)
        compose.onNodeWithTag(SessionTags.EMAIL).performTextInput("me@stub.invalid")
        compose.onNodeWithTag(SessionTags.PASSWORD).performTextInput("pw-123456")
        compose.onNodeWithTag(SessionTags.SIGN_IN).performClick()
        waitFor("tab-bar")
        waitFor(NowTags.SCREEN)
        return a
    }

    /** 나 탭 → [프로필] → [기본 캐릭터로 되돌리기] → [되돌리기]. */
    private fun removePhoto() {
        app!!.requests.trySend(RouteRequest(AingRoute.Me, accept = false))
        compose.waitUntil(20_000) { compose.onAllNodes(hasScrollAction()).fetchSemanticsNodes().isNotEmpty() }
        settle()
        // 나 탭 메뉴 줄 [프로필 · 사진 · 별명](화면 아래쪽 — 굴려서 찾는다).
        compose.onAllNodes(hasScrollAction())[0].performScrollToNode(hasText("사진 · 별명", substring = true))
        compose.onNode(hasText("사진 · 별명", substring = true) and hasClickAction()).performClick()
        waitFor(ProfileTags.AVATAR_REMOVE)
        compose.onNodeWithTag(ProfileTags.AVATAR_REMOVE).performScrollTo().performClick()
        waitFor(ProfileTags.AVATAR_REMOVE_CONFIRM)
        compose.onNodeWithTag(ProfileTags.AVATAR_REMOVE_CONFIRM).performClick()
    }

    private fun noticeIs(text: String): Boolean =
        compose.onAllNodesWithTag(ProfileTags.AVATAR_REMOVE_NOTICE, useUnmergedTree = true).fetchSemanticsNodes().any { node ->
            node.config.getOrNull(SemanticsProperties.Text)?.any { it.text == text } == true
        }

    private fun settle() {
        compose.waitForIdle()
        Thread.sleep(900)
        compose.waitForIdle()
    }

    private fun waitFor(tag: String) = compose.waitUntil(20_000) { compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty() }

    private fun shot(name: String) {
        compose.onNodeWithTag(ProfileTags.AVATAR_REMOVE_NOTICE).performScrollTo()
        settle()
        rawShot(name)
    }

    private fun rawShot(name: String) {
        val bitmap = requireNotNull(instrumentation.uiAutomation.takeScreenshot()) { "화면을 찍지 못했다" }
        val dir = File(instrumentation.targetContext.getExternalFilesDir(null), "evidence").apply { mkdirs() }
        val file = File(dir, "$name.png")
        file.outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        println("AINGCHECK-EVIDENCE ${file.path}")
        assertTrue(file.length() > 0)
    }

    private companion object {
        val LEGACY_URL = "https://stub.invalid/storage/v1/object/public/avatars/${StubPeople.ME}.jpg?v=1"
    }
}
