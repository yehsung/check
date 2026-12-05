// 〔판 13 · F25 · 대표 #d_omVfQ263wPhw〕 운영자가 이름을 가린 그룹 — 그룹 상세 · 그룹 설정에 한 줄(아이폰 1.0.24 와 같은 글). 기기 확인(에뮬레이터, 창 없이).
// 조립 셸(AingShell → NavGraph — 앱과 같은 길)을 그룹 문이 열린 기기 스텁 서버(소켓 0 · 운영 호출 없음)에 잇는다. 찍은 PNG 는 앱 외부 파일 폴더 evidence/ 에 둔다.
package com.yehsung.aingcheck.android.screens.groups

import android.graphics.Bitmap
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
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
import com.yehsung.aingcheck.android.screens.now.NowTags
import com.yehsung.aingcheck.android.shell.AingShell
import com.yehsung.aingcheck.android.shell.ShellPhases
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.ui.screens.groups.GroupManageTags
import com.yehsung.aingcheck.ui.screens.session.SessionTags
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.flow.receiveAsFlow
import org.junit.After
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

@RunWith(AndroidJUnit4::class)
class GroupNameHiddenDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()
    private var app: AssembledStubApp? = null

    @After
    fun tearDown() {
        instrumentation.runOnMainSync { app?.close() }
    }

    @Test
    fun hiddenNameGroupSaysSoOnInfoAndSettings() {
        signIn()
        app!!.requests.trySend(RouteRequest(AingRoute.Group(TEAM), accept = false))
        waitFor(GroupManageTags.INFO)
        waitFor(GroupManageTags.NAME_HIDDEN_NOTE)
        assertTrue(shows(NOTE))
        settle()
        shot("f25-1-group-info")
        compose.onNodeWithTag(GroupManageTags.GEAR).performClick()
        waitFor(GroupManageTags.SETTINGS)
        waitFor(GroupManageTags.NAME_HIDDEN_NOTE)
        compose.onNodeWithTag(GroupManageTags.NAME_HIDDEN_NOTE).performScrollTo()
        settle()
        shot("f25-2-group-settings")
    }

    // ---------------------------------------------------------------- 조립

    private val routes: (StubCall) -> Pair<Int, String>? = { call ->
        when (call.rpc) {
            ServerModeFixtures.APP_BOOTSTRAP -> 200 to ServerModeFixtures.appBootstrapGroup
            ServerModeFixtures.TEAM_MINE -> 200 to """{"status":"ok","mode":"group","teams":[{"team_id":"$TEAM","name":"새벽 커피단","name_hidden":true,""" +
                """"role":"owner","visibility":"public","join_policy":"open","admin_managed":false,"member_count":3,"member_cap":50,""" +
                """"weekly_goal_hours":40,"joined_at":"2026-12-01T03:00:00+00:00","prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},""" +
                """"invite":null,"pending_requests":0,"chat_unread":0,"invite_by_members":false}],"requests_out":[]}"""
            else -> null
        }
    }

    private fun signIn() {
        val a = AssembledStubApp(instrumentation.targetContext.filesDir, duelsEnabled = false, extra = routes)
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
    }

    private fun shows(text: String) = compose.onAllNodesWithText(text, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    private fun settle() {
        compose.waitForIdle()
        Thread.sleep(900)
        compose.waitForIdle()
    }

    private fun waitFor(tag: String) = compose.waitUntil(20_000) { compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty() }

    private fun shot(name: String) {
        val bitmap = requireNotNull(instrumentation.uiAutomation.takeScreenshot()) { "화면을 찍지 못했다" }
        val dir = File(instrumentation.targetContext.getExternalFilesDir(null), "evidence").apply { mkdirs() }
        val file = File(dir, "$name.png")
        file.outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        println("AINGCHECK-EVIDENCE ${file.path}")
        assertTrue(file.length() > 0)
    }

    private companion object {
        const val TEAM = "d0000000-0000-4000-8000-000000007ea1"
        const val NOTE = "운영자가 이 그룹 이름을 가렸어요 · 그룹 밖에서는 이름이 보이지 않아요"
    }
}
