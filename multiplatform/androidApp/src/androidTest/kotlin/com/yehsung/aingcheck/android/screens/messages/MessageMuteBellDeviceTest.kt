// 〔판 13 · A05〕 1:1 대화 알림 끄기 종(계약 A05-message-mute-contract.md · 결재 #d_2V3yhtqpN0GN) — 에뮬레이터(창 없이) · 스텁 서버(운영 호출 없음).
//  ① 함수 있는 서버: 머리 ⋯ 앞에 종 → 누르면 빗금 종 · '이 대화 알림을 껐어요' · 본문 {"p_peer_id","p_muted":true}
//  ② 서버 거절: 종이 돌아오고 빨간 한 줄
//  ③ 함수 없는 서버(404 · PGRST202 — 운영 적용 전): 종 없음 · ⋯ 그대로
// 찍은 PNG 는 앱 외부 파일 폴더 evidence/ 에 둔다.
package com.yehsung.aingcheck.android.screens.messages

import android.graphics.Bitmap
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.core.stores.messages.MessageMuteText
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.core.stores.messages.NaturalKoNameCollation
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.screens.messages.ConversationScreen
import com.yehsung.aingcheck.ui.screens.messages.MessagesTags
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(AndroidJUnit4::class)
class MessageMuteBellDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()

    private class Rig(val h: ScreenHarness, val scope: TestScope, val store: MessagesStore)

    /** [mine] null = 함수 없음(404). [setReply] = message_mute_set 응답. */
    private fun rig(mine: String?, setReply: (RecordedRequest) -> String): Rig {
        val scope = TestScope()
        val h = ScreenHarness(scope, DemoFixtures(emptyList()))
        h.serverMode = TestServerMode.group
        h.overrideStatus = { r -> if (r.rpcName == "message_mutes_mine" && mine == null) 404 else null }
        h.override = { r ->
            when (r.rpcName) {
                "message_mutes_mine" -> mine ?: MISSING_FUNCTION
                "message_mute_set" -> setReply(r)
                "message_history_with_pokes" -> "[" + (1..6).reversed().joinToString(",") { n -> head("h-$n", (10 - n) * 60L, mine = n % 3 == 0, body = "이야기 $n") } + "]"
                "message_unread_summary" -> """{"status":"ok","total":0,"peers":[]}"""
                "app_user_directory" -> "[" + person(MINT, "민트초코") + "]"
                "mark_conversation_read" -> """{"status":"ok","advanced":true,"unread":0,"poke_advanced":true,"poke_unread":0}"""
                "message_threads" -> "[]"
                "message_page" -> "[]"
                else -> if (r.method == "GET" && r.path == "/rest/v1/profiles") """[{"focus_mode":false}]""" else null
            }
        }
        instrumentation.runOnMainSync { h.signIn(ME) }
        pump(scope)
        val store = MessagesStore(h.context, h.storeScope, NaturalKoNameCollation, newLocalID = { "local-1" }, chatMarkdown = true, perPeerMuteGate = true)
        instrumentation.runOnMainSync { store.appDidBecomeActive() }
        pump(scope)
        compose.setContent {
            AingTheme(dark = false) {
                CompositionLocalProvider(LocalScreenTicking provides false) {
                    Box(Modifier.fillMaxSize().background(AingTheme.colors.background).systemBarsPadding()) {
                        ConversationScreen(store, MINT, onBack = {}, composerState = rememberTextFieldState())
                    }
                }
            }
        }
        pump(scope)
        compose.waitUntil(15_000) { exists(MessagesTags.bubble("h-6")) }
        return Rig(h, scope, store)
    }

    @Test
    fun bellMutesThisConversationAndFailuresPutItBack() {
        val r = rig(mine = """{"status":"ok","peer_ids":[]}""") { req ->
            """{"status":"ok","peer_id":"$MINT","muted":${req.bodyText.contains("\"p_muted\":true")}}"""
        }
        compose.waitUntil(10_000) { exists(MessagesTags.MUTE_BELL) }
        assertEquals(MessageMuteText.muteAction, description(MessagesTags.MUTE_BELL))
        shot("mute-bell-1-on")

        compose.onNodeWithTag(MessagesTags.MUTE_BELL).performClick()
        pump(r.scope)
        compose.waitUntil(5_000) { description(MessagesTags.MUTE_BELL) == MessageMuteText.unmuteAction }
        assertEquals(MessageMuteText.mutedNotice, text(MessagesTags.MUTE_NOTICE))
        assertEquals(listOf("""{"p_peer_id":"$MINT","p_muted":true}"""), r.h.requests.filter { it.rpcName == "message_mute_set" }.map { it.bodyText })
        shot("mute-bell-2-muted")
    }

    @Test
    fun refusalPutsTheBellBackWithARedLine() {
        val r = rig(mine = """{"status":"ok","peer_ids":[]}""") { """{"status":"invalid"}""" }
        compose.waitUntil(10_000) { exists(MessagesTags.MUTE_BELL) }
        compose.onNodeWithTag(MessagesTags.MUTE_BELL).performClick()
        pump(r.scope)
        compose.waitUntil(5_000) { exists(MessagesTags.MUTE_NOTICE) }
        assertEquals(MessageMuteText.failed, text(MessagesTags.MUTE_NOTICE))
        assertEquals(MessageMuteText.muteAction, description(MessagesTags.MUTE_BELL))
        shot("mute-bell-3-failed")
    }

    @Test
    fun noBellBeforeTheServerHasTheFunction() {
        val r = rig(mine = null) { """{"status":"ok"}""" }
        pump(r.scope)
        settle()
        assertFalse("함수 없는 서버에 종이 섰다", exists(MessagesTags.MUTE_BELL))
        assertEquals(1, r.h.requests.count { it.rpcName == "message_mutes_mine" })
        shot("mute-bell-4-no-function")
    }

    // ---------------------------------------------------------------- 공용

    private fun description(tag: String): String? =
        compose.onAllNodesWithTag(tag).fetchSemanticsNodes().firstOrNull()?.config?.getOrNull(SemanticsProperties.ContentDescription)?.firstOrNull()

    private fun text(tag: String): String =
        compose.onNodeWithTag(tag).fetchSemanticsNode().config.getOrNull(SemanticsProperties.Text).orEmpty().joinToString("") { it.text }

    private fun settle() {
        compose.waitForIdle()
        Thread.sleep(700)
        compose.waitForIdle()
    }

    private fun pump(scope: TestScope) {
        repeat(6) {
            instrumentation.runOnMainSync { scope.testScheduler.advanceUntilIdle() }
            compose.waitForIdle()
        }
    }

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    private fun shot(name: String) {
        compose.waitForIdle()
        Thread.sleep(300)
        val bitmap = requireNotNull(instrumentation.uiAutomation.takeScreenshot()) { "화면을 찍지 못했다" }
        val dir = File(instrumentation.targetContext.getExternalFilesDir(null), "evidence").apply { mkdirs() }
        File(dir, "$name.png").outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        println("AINGCHECK-EVIDENCE ${File(dir, "$name.png").path}")
    }

    private companion object {
        const val ME = DemoFixtures.DEMO_USER
        const val MINT = "d0000000-0000-4000-8000-0000000000a1"
        const val TEAM = "team-1"
        /** 데모 시계(2026-09-17 14:05 KST). */
        const val NOW = 1_789_621_500L
        const val MISSING_FUNCTION = """{"code":"PGRST202","message":"Could not find the function public.message_mutes_mine without parameters in the schema cache"}"""

        fun person(id: String, name: String): String =
            """{"user_id":"$id","display_name":"$name","avatar_url":null,"is_working":true,"message_capable":true,"center":null,""" +
                """"status_message":null,"focus_mode":false,"team_ids":["$TEAM"]}"""

        fun head(id: String, secondsAgo: Long, mine: Boolean, body: String): String {
            val from = if (mine) ME else MINT
            val to = if (mine) MINT else ME
            return """{"id":"$id","from_user":"$from","to_user":"$to","body":"$body","created_at":null,"is_mine":$mine,""" +
                """"peer_user_id":"$MINT","peer_display_name":"민트초코","peer_avatar_url":null,"created_epoch":${NOW - secondsAgo},""" +
                """"read_by_peer":${if (mine) "true" else "null"},"unread":${if (mine) "null" else "false"},"kind":"message"}"""
        }
    }
}
