// 새 디자인 기준점 증거(에뮬레이터, HANDOFF §0-1): **조립된 셸**(AssemblyDeviceTest 와 같은 스텁 앱 한 벌 — 운영 서버 안 씀)로
// 로그인 화면 → 로그인 → 탭 다섯(지금 · 메시지 · 순위 · 게임 고르기 · 나) → 설정을 밝음 · 어두움으로 찍는다.
// v14-pre-design(디자인 전)과 단계마다 같은 시험으로 찍어 '기능 탓 / 디자인 탓'을 가른다. 찍기는 UiAutomation.takeScreenshot(화면 전체).
// PNG 는 앱 외부 파일 폴더 evidence/ 에 두고 호스트가 adb pull 한다(TabBarEvidenceDeviceTest 와 같은 절차 — am instrument 로 돌린다).
// 판정은 하지 않는다(그림만) — 화면이 섰는지만 표식으로 기다린다.
package com.yehsung.aingcheck.android.shell

import com.yehsung.aingcheck.core.wire.models.AppBootstrap
import android.graphics.Bitmap
import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.android.app.AssembledStubApp
import com.yehsung.aingcheck.android.screens.messages.StubCall
import com.yehsung.aingcheck.core.session.app.SessionClock
import com.yehsung.aingcheck.core.wire.SwiftISO8601
import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.android.routing.AingTab
import com.yehsung.aingcheck.android.routing.RouteRequest
import com.yehsung.aingcheck.android.screens.now.NowTags
import com.yehsung.aingcheck.ui.screens.session.SessionTags
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.flow.receiveAsFlow
import org.junit.After
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

@RunWith(AndroidJUnit4::class)
class DesignScreensEvidenceDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()
    private var app: AssembledStubApp? = null

    @After
    fun tearDown() {
        instrumentation.runOnMainSync { app?.close() }
    }

    @Test fun light() = screens(dark = false)
    @Test fun dark() = screens(dark = true)

    private fun screens(dark: Boolean) {
        val mode = if (dark) "dark" else "light"
        val label = System.getProperty("aingcheck.evidence.label") ?: InstrumentationRegistry.getArguments().getString("label") ?: "shot"
        val a = AssembledStubApp(instrumentation.targetContext.filesDir, duelsEnabled = true, extra = groupRoutes)
        app = a
        compose.setContent {
            AingTheme(dark = dark) {
                CompositionLocalProvider(LocalScreenTicking provides false) {
                    val phase by a.phone.session.phaseFlow.collectAsState()
                    val flow = remember { a.requests.receiveAsFlow() }
                    AingShell(ShellPhases.of(phase), flow, onVisibleRoute = {}, onAccept = {}, app = a.screens)
                }
            }
        }
        instrumentation.runOnMainSync { a.phone.start() }
        compose.waitUntil(20_000) { exists(SessionTags.LOGIN_SCREEN) }
        settle()
        shot("$label-login-$mode")
        compose.onNodeWithTag(SessionTags.EMAIL).performTextInput("me@stub.invalid")
        compose.onNodeWithTag(SessionTags.PASSWORD).performTextInput("pw-123456")
        compose.onNodeWithTag(SessionTags.SIGN_IN).performClick()
        compose.waitUntil(20_000) { exists(ShellTabTags.BAR) && exists(NowTags.SCREEN) }
        settle(2_000)
        for (tab in AingTab.entries) {
            compose.onNodeWithTag(ShellTabTags.icon(tab), useUnmergedTree = true).performClick()
            settle(1_500)
            shot("$label-tab-${tab.name.lowercase()}-$mode")
        }
        a.requests.trySend(RouteRequest(AingRoute.Settings))
        settle(1_500)
        shot("$label-settings-$mode")
        // 〔새 디자인 2단계 나 탭 안쪽〕 하위 머리줄(C12)이 상태 막대와 겹치지 않는지 — 골든은 본문만 그려 머리를 못 본다.
        for ((name, route) in listOf("shop" to AingRoute.Shop, "feedback" to AingRoute.Feedback(null))) {
            a.requests.trySend(RouteRequest(route))
            settle(1_500)
            shot("$label-$name-$mode")
        }
        // 〔새 디자인 2단계 · 그룹 화면〕 무대 · 정보 판 · 3열 단추 · 순위(가짜 board 여섯 — 근무 중 셋). 앞 장면은 그룹 없이 그대로 찍힌다.
        instrumentation.runOnMainSync {
            withGroup = true
            // 가짜 서버의 app_bootstrap 은 legacy(그룹 문 닫힘)라 그룹 화면이 열리자마자 닫힌다 — 이 장면만 그룹 문을 연다.
            val gate = a.phone.context.serverGate
            val boot = gate.state.bootstrap ?: AppBootstrap()
            gate.applyBootstrap(
                a.phone.session?.userID ?: "me",
                boot.copy(mode = "group", features = (boot.features ?: AppBootstrap.Features()).copy(groupsUi = true, teamChat = true)),
            )
            a.phone.groups.handleTeamSignal()
        }
        compose.waitUntil(10_000) { a.phone.groups.groups.any { it.teamId == GROUP } }
        // [대화방 n] 단추는 안 읽은 수를 받은 뒤에 선다(받기 전 = 방 없음).
        instrumentation.runOnMainSync { a.phone.teamChat.refreshUnread() }
        compose.waitUntil(10_000) { a.phone.teamChat.rooms.any { it.teamID == GROUP } }
        a.requests.trySend(RouteRequest(AingRoute.Group(GROUP)))
        try {
            compose.waitUntil(10_000) { exists("group-rank-row:u-2") }
        } catch (e: Throwable) {
            shot("$label-groupfail-$mode")
            throw AssertionError("그룹 순위 줄이 안 섰다 — 받은 호출: ${synchronized(seenRpcs) { seenRpcs.toList() }}", e)
        }
        settle(1_500)
        shot("$label-group-$mode")
    }

    @Volatile private var withGroup = false

    private val seenRpcs = mutableListOf<String>()

    private val groupRoutes: (StubCall) -> Pair<Int, String>? = { call ->
        if (withGroup) synchronized(seenRpcs) { seenRpcs += (call.rpc ?: "${call.method} ${call.path}") }
        when {
            !withGroup -> null
            call.rpc == "team_mine" -> 200 to """{"status":"ok","mode":"group","teams":[$TEAM_ROW],"requests_out":[]}"""
            call.rpc == "team_status_board" -> 200 to board()
            call.rpc == "team_chat_unread" -> 200 to """{"status":"ok","items":[{"team_id":"$GROUP","unread":4}]}"""
            else -> null
        }
    }

    private fun board(): String {
        val now = SessionClock.demoInstant
        fun row(id: String, name: String, role: String, character: String, week: Long, working: Boolean, ago: Int = 4_800, visible: Boolean = true): String {
            val since = if (working) "\"" + SwiftISO8601.format(now.addingTimeInterval(-ago.toDouble())) + "\"" else "null"
            val work = if (visible) """{"visible":true,"is_working":$working,"working_since":$since,"today_seconds":3600,"week_seconds":$week,"stale":false}"""
            else """{"visible":false,"is_working":null,"working_since":null,"today_seconds":null,"week_seconds":null,"stale":null}"""
            return """{"user_id":"$id","display_name":"$name","avatar_url":null,"character":"$character","status_message":null,"role":"$role","center":null,""" +
                """"focus_mode":null,"badge":null,"work":$work}"""
        }
        val me = app?.phone?.session?.userID ?: "me"
        val rows = listOf(
            row("u-2", "다나", "member", "squirrel", 26 * 3600L + 5 * 60, working = true),
            row("u-3", "민준", "deputy", "shiba", 22 * 3600L + 40 * 60, working = true, ago = 1_500),
            row(me, "지우", "owner", "aing", 15 * 3600L + 48 * 60, working = true, ago = 900),
            row("u-4", "하린", "member", "jellyfish", 12 * 3600L + 10 * 60, working = false),
            row("u-5", "서연", "member", "ghost", 8 * 3600L + 30 * 60, working = false),
            row("u-6", "도윤", "member", "robot", 0, working = false, visible = false),
        )
        val total = (26 * 3600L + 5 * 60) + (22 * 3600L + 40 * 60) + (15 * 3600L + 48 * 60) + (12 * 3600L + 10 * 60) + (8 * 3600L + 30 * 60)
        return """{"status":"ok","team":{"team_id":"$GROUP","name":"새벽반","member_count":6,"my_role":"owner","week_seconds_total":$total},"members":[${rows.joinToString(",")}]}"""
    }

    private companion object {
        const val GROUP = "team-1"
        const val TEAM_ROW = """{"team_id":"team-1","name":"새벽반","role":"owner","visibility":"public","join_policy":"open",""" +
            """"admin_managed":false,"member_count":6,"member_cap":50,"weekly_goal_hours":40,"joined_at":"2026-09-01T03:00:00+00:00",""" +
            """"prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},"invite":{"code":"DAWN2026","link":null},"pending_requests":2,"chat_unread":4,""" +
            """"invite_by_members":false}"""
    }

    private fun settle(ms: Long = 800) {
        compose.waitForIdle()
        Thread.sleep(ms)
        compose.waitForIdle()
    }

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    private fun shot(name: String) {
        val bitmap = requireNotNull(instrumentation.uiAutomation.takeScreenshot()) { "화면을 찍지 못했다" }
        val dir = File(instrumentation.targetContext.getExternalFilesDir(null), "evidence").apply { mkdirs() }
        File(dir, "$name.png").outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        println("AINGCHECK-EVIDENCE ${File(dir, "$name.png").path}")
    }
}
