// 〔판 13 · A05〕 1:1 대화 알림 끄기 종(계약 A05-message-mute-contract.md · 결재 #d_2V3yhtqpN0GN) — 데스크톱 오프스크린.
//  ① 함수 없는 서버(404 · PGRST202 — 운영 적용 전)는 종이 없다. 기준선: 함수 있는 서버는 머리 ⋯ 앞에 종.
//  ② 종을 누르면 곧바로 빗금 종 · '이 대화 알림을 껐어요' · 본문 {"p_peer_id","p_muted"}. 다시 누르면 켜짐.
//  ③ 서버 거절이면 종이 돌아오고 빨간 한 줄. ④ 게이트가 꺼진 조립(Windows)은 종이 없고 묻지도 않는다.
package com.yehsung.aingcheck.ui.screens.messages

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertContentDescriptionEquals
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.messages.MessageMuteText
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.RepoScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenScene
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenTestCollation
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals

@OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
class MessageMuteBellDesktopTest {
    private val art = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }

    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private fun frame(content: @Composable () -> Unit): @Composable () -> Unit = {
        CompositionLocalProvider(LocalScreenTicking provides false) {
            ScreenScene(false, art, Modifier.size(W.dp, H.dp)) { modifier ->
                Box(modifier.background(AingTheme.colors.background)) { content() }
            }
        }
    }

    private class Rig(val h: ScreenHarness, val store: MessagesStore) {
        fun reads(): List<RecordedRequest> = h.requests.filter { it.rpcName == "message_mutes_mine" }
        fun sets(): List<RecordedRequest> = h.requests.filter { it.rpcName == "message_mute_set" }
    }

    /** [mine] null = 함수 없음(404). [setReply] = message_mute_set 응답(본문을 보고 고른다). */
    private fun TestScope.rig(
        mine: String? = """{"status":"ok","peer_ids":[]}""",
        setReply: (RecordedRequest) -> String = { r -> """{"status":"ok","peer_id":"$PEER","muted":${r.bodyText.contains("\"p_muted\":true")}}""" },
        gate: Boolean = true,
    ): Rig {
        val history = """[{"id":"m-1","from_user":"$PEER","to_user":"${DemoFixtures.DEMO_USER}","body":"회의 자료 보셨어요?","created_at":null,"is_mine":false,""" +
            """"peer_user_id":"$PEER","peer_display_name":"민트","peer_avatar_url":null,"created_epoch":1789617900,"read_by_peer":null,"unread":false,"kind":"message"}]"""
        val h = ScreenHarness(this, DemoFixtures(DemoFixtures.base))
        h.overrideStatus = { r -> if (r.rpcName == "message_mutes_mine" && mine == null) 404 else null }
        h.override = { r ->
            when {
                r.rpcName == "message_mutes_mine" -> mine ?: MISSING_FUNCTION
                r.rpcName == "message_mute_set" -> setReply(r)
                r.rpcName == "message_history_with_pokes" -> history
                r.rpcName == "message_unread_summary" -> """{"status":"ok","total":0,"peers":[]}"""
                r.rpcName == "mark_conversation_read" -> """{"status":"ok","advanced":true,"unread":0,"poke_advanced":true,"poke_unread":0}"""
                r.rpcName == "message_page" -> "[]"
                r.rpcName == "app_user_directory" -> "[]"
                else -> null
            }
        }
        h.signIn()
        advanceUntilIdle()
        val store = MessagesStore(h.context, h.storeScope, ScreenTestCollation, newLocalID = { "local-1" }, perPeerMuteGate = gate)
        store.appDidBecomeActive()
        advanceUntilIdle()
        return Rig(h, store)
    }

    private val hasState = { state: String -> SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, state) }

    @Test
    fun noBellWhileTheServerHasNoFunctionAndABellOnceItDoes() = runTest {
        val missing = rig(mine = null)
        runComposeUiTest {
            setContent { frame { ConversationScreen(missing.store, PEER, onBack = {}, composerState = rememberTextFieldState()) }() }
            waitForIdle()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(MessagesTags.MORE_MENU).assertExists()
            onNodeWithTag(MessagesTags.MUTE_BELL).assertDoesNotExist()
        }
        assertEquals(1, missing.reads().size, "대화가 서면 한 번 묻는다")

        // 기준선: 함수 있는 서버 — 종이 선다(켜짐).
        val ready = rig()
        runComposeUiTest {
            setContent { frame { ConversationScreen(ready.store, PEER, onBack = {}, composerState = rememberTextFieldState()) }() }
            waitForIdle()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(MessagesTags.MUTE_BELL).assertContentDescriptionEquals(MessageMuteText.muteAction)
            onNodeWithTag(MessagesTags.MUTE_BELL).assert(hasState(MessageMuteText.unmutedState))
        }
    }

    @Test
    fun tappingTheBellMutesAtOnceSaysSoAndTappingAgainUnmutes() = runTest {
        val r = rig()
        runComposeUiTest {
            setContent { frame { ConversationScreen(r.store, PEER, onBack = {}, composerState = rememberTextFieldState()) }() }
            waitForIdle()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(MessagesTags.MUTE_BELL).performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(MessagesTags.MUTE_BELL).assertContentDescriptionEquals(MessageMuteText.unmuteAction)
            onNodeWithTag(MessagesTags.MUTE_BELL).assert(hasState(MessageMuteText.mutedState))
            onNodeWithText(MessageMuteText.mutedNotice).assertExists()

            onNodeWithTag(MessagesTags.MUTE_BELL).performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(MessagesTags.MUTE_BELL).assertContentDescriptionEquals(MessageMuteText.muteAction)
            onNodeWithText(MessageMuteText.unmutedNotice).assertExists()
        }
        assertEquals(
            listOf("""{"p_peer_id":"$PEER","p_muted":true}""", """{"p_peer_id":"$PEER","p_muted":false}"""),
            r.sets().map { it.bodyText },
        )
    }

    @Test
    fun aRefusalPutsTheBellBackWithARedLine() = runTest {
        val r = rig(setReply = { """{"status":"invalid"}""" })
        runComposeUiTest {
            setContent { frame { ConversationScreen(r.store, PEER, onBack = {}, composerState = rememberTextFieldState()) }() }
            waitForIdle()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(MessagesTags.MUTE_BELL).performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(MessagesTags.MUTE_BELL).assertContentDescriptionEquals(MessageMuteText.muteAction)
            onNodeWithText(MessageMuteText.failed).assertExists()
        }
        assertEquals(1, r.sets().size)
    }

    @Test
    fun frozenWindowsBuildHasNoBellAndAsksNothing() = runTest {
        val r = rig(gate = false)
        runComposeUiTest {
            setContent { frame { ConversationScreen(r.store, PEER, onBack = {}, composerState = rememberTextFieldState()) }() }
            waitForIdle()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(MessagesTags.MORE_MENU).assertExists()
            onNodeWithTag(MessagesTags.MUTE_BELL).assertDoesNotExist()
        }
        assertEquals(0, r.reads().size)
    }

    private companion object {
        const val MISSING_FUNCTION = """{"code":"PGRST202","message":"Could not find the function public.message_mutes_mine without parameters in the schema cache"}"""
        const val PEER = "d0000000-0000-4000-8000-0000000000a1"
        const val W = 380
        const val H = 640
    }
}
