// 〔판 13 · F14 #d_rAvvx3UVWDZX "지금 하기"〕 그룹 대화방에서 한 번 못 받은 프로필 사진을 60초 뒤 다시 받는다(아이폰과 같은 60초).
// 예전: 앱이 사는 동안 다시 묻지 않아 그 얼굴이 계속 캐릭터로 남았다. 에뮬레이터(창 없이) · 스텁 서버(운영 호출 없음) · 시험 시계로 잰다.
// 사진은 시험이 만든 단색 그림(실제 사람 사진 아님). 찍은 PNG 는 앱 외부 파일 폴더 evidence/ 에 둔다.
package com.yehsung.aingcheck.android.screens.groupchat

import android.graphics.Bitmap
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.core.session.app.ServerGate
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.screens.groupchat.TeamChatRoomScreen
import com.yehsung.aingcheck.ui.screens.groups.TeamChatTags
import com.yehsung.aingcheck.ui.screens.session.kit.AvatarPhotoLoader
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenArt
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.screens.session.kit.ScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.util.concurrent.atomic.AtomicInteger
import kotlin.time.Duration.Companion.seconds
import kotlin.time.TestTimeSource

@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(AndroidJUnit4::class)
class ChatAvatarRetryDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()

    @Test
    fun avatarThatFailedOnceIsFetchedAgainAfterSixtySeconds() {
        val scope = TestScope()
        val h = ScreenHarness(scope, DemoFixtures(emptyList()))
        h.serverMode = TestServerMode.group
        h.prefs.putString(ServerGate.STORE_KEY, """{"user_id":"$ME","bootstrap":${ServerModeFixtures.appBootstrapGroup}}""")
        h.override = { r ->
            when (r.rpcName) {
                ServerModeFixtures.TEAM_MINE -> TEAM_MINE
                "team_chat_page" -> if (r.bodyText.contains("p_before")) """{"status":"ok","items":[],"next":null}""" else ROOM_PAGE
                "team_chat_mark_read" -> """{"status":"ok"}"""
                "team_chat_unread" -> """{"status":"ok","items":[]}"""
                else -> null
            }
        }
        val groups = GroupsStore(h.context, h.storeScope)
        val store = TeamChatStore(h.context, groups, h.storeScope)
        instrumentation.runOnMainSync { h.signIn(ME) }
        pump(scope)

        // 첫 받기는 실패(망이 잠깐 끊김), 그다음은 빨간 사진.
        val calls = AtomicInteger(0)
        val red = Bitmap.createBitmap(64, 64, Bitmap.Config.ARGB_8888).apply { eraseColor(android.graphics.Color.rgb(230, 60, 60)) }.asImageBitmap()
        val clock = TestTimeSource()
        val art = ScreenArt(AvatarPhotoLoader { url -> if (url != AVATAR) null else if (calls.incrementAndGet() == 1) null else red }, clock)
        val shown = mutableStateOf(true)
        compose.setContent {
            AingTheme(dark = false) {
                CompositionLocalProvider(LocalScreenTicking provides false, LocalScreenArt provides art) {
                    Box(Modifier.fillMaxSize().background(AingTheme.colors.background).systemBarsPadding()) {
                        if (shown.value) TeamChatRoomScreen(store, TEAM, onBack = {})
                    }
                }
            }
        }
        pump(scope)
        compose.waitUntil(15_000) { compose.onAllNodesWithTag(TeamChatTags.avatar(1), useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty() }
        compose.waitUntil(10_000) { calls.get() >= 1 }
        settle()
        assertEquals("처음 열 때 한 번 받아야 한다", 1, calls.get())
        shot("avatar-retry-1-failed-shows-character")

        // 60초 안에 방을 다시 열면 다시 묻지 않는다(줄마다 요청이 쌓이지 않게).
        clock += 30.seconds
        reopen(shown, scope)
        assertEquals("60초 안에 다시 물었다", 1, calls.get())

        // 60초가 지나 다시 그리면 다시 받는다 → 사진 얼굴.
        clock += 31.seconds
        reopen(shown, scope)
        compose.waitUntil(10_000) { calls.get() >= 2 }
        settle()
        assertEquals("60초가 지났는데 다시 받지 않았다 — 얼굴이 계속 캐릭터로 남는다", 2, calls.get())
        shot("avatar-retry-2-fetched-again")
    }

    private fun reopen(shown: androidx.compose.runtime.MutableState<Boolean>, scope: TestScope) {
        compose.runOnUiThread { shown.value = false }
        settle()
        compose.runOnUiThread { shown.value = true }
        pump(scope)
        compose.waitUntil(15_000) { compose.onAllNodesWithTag(TeamChatTags.avatar(1), useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty() }
        settle()
    }

    private fun settle() {
        compose.waitForIdle()
        Thread.sleep(500)
        compose.waitForIdle()
    }

    private fun pump(scope: TestScope) {
        repeat(6) {
            instrumentation.runOnMainSync { scope.testScheduler.advanceUntilIdle() }
            compose.waitForIdle()
        }
    }

    private fun shot(name: String) {
        compose.waitForIdle()
        Thread.sleep(400)
        val bitmap = requireNotNull(instrumentation.uiAutomation.takeScreenshot()) { "화면을 찍지 못했다" }
        val dir = File(instrumentation.targetContext.getExternalFilesDir(null), "evidence").apply { mkdirs() }
        File(dir, "$name.png").outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        println("AINGCHECK-EVIDENCE ${File(dir, "$name.png").path}")
    }

    private companion object {
        const val ME = DemoFixtures.DEMO_USER
        const val TEAM = "team-1"
        const val AVATAR = "https://example.invalid/avatars/friend-1.jpg"

        val TEAM_MINE =
            """{"status":"ok","mode":"group","teams":[{"team_id":"$TEAM","name":"소마","role":"member","visibility":"public","join_policy":"open",""" +
                """"admin_managed":false,"member_count":80,"member_cap":80,"weekly_goal_hours":40,"joined_at":"2026-09-01T03:00:00+00:00",""" +
                """"prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},"invite":null,"pending_requests":0,"chat_unread":0}],"requests_out":[]}"""

        private val FRIEND =
            """{"user_id":"a1111111-1111-4111-8111-111111111111","display_name":"새벽코더","avatar_url":"$AVATAR","character":"aing","status_message":null,"focus_mode":null,"center":null,"badge":null}"""
        private val MINT =
            """{"user_id":"d0000000-0000-4000-8000-0000000000a1","display_name":"민트초코","avatar_url":null,"character":"aing","status_message":null,"focus_mode":null,"center":null,"badge":null}"""

        /** 새벽코더(사진 있음) · 민트초코(사진 없음)가 번갈아 쓴 네 줄. 최신부터. */
        val ROOM_PAGE: String = run {
            val lines = (4 downTo 1).map { id ->
                val from = if (id % 2 == 1) FRIEND else MINT
                """{"message_id":$id,"from":$from,"from_deleted":false,"body":"얼굴 확인 $id","photo":null,"created_at":"2026-09-16T12:0$id:00Z","hidden":false}"""
            }
            """{"status":"ok","items":[""" + lines.joinToString(",") + """],"next":null}"""
        }
    }
}
