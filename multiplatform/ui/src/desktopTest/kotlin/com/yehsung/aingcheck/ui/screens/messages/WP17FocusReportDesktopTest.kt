// 계약: server-contract.md §3-1 set_focus_mode · §3-11 · §13-6 A · §13-7 · WBS WP-17 시험(집중 켬/끔 · PGRST202 숨김 · 스냅숏) · 가정 A-08 · SF-05 · SF-07
//
// 〔판 10 · WP-17〕 데스크톱 오프스크린(java.awt.headless=true) — 스토어는 ScreenHarness(진짜 세션 + 스텁 서버)로 채우고 그리기는 그 뒤 값으로만.
//  ① 스냅숏(밝음): 대화 입력줄의 '집중을 끄면 보낼 수 있어요 [끄기]'(기준선 = 함수 없는 서버 — 판 7 "맥에서 끄라" 한 줄) ·
//     정지된 계정의 신고 시트(기준선 = 제보 문이 없는 조립 — [제보하기] 단추 하나만 다르다). 골든: ui/snapshots/screens/messages/desktop/.
//  ② 화면 → 스토어: [끄기] · 대화 목록 [끄기] · 설정 '집중 모드' 스위치가 set_focus_mode 하나만 부른다(profiles PATCH 0) · 함수 없으면 셋 다 숨는다.
//  ③ 정지된 계정의 신고 시트는 사유 · 입력 · [신고 보내기] 대신 안내 + [제보하기](시트를 닫고 제보 문을 연다) — 1:1 · 대결 · 대화방 시트가 같은 판.
package com.yehsung.aingcheck.ui.screens.messages

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.isToggleable
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.text.BlockReportText
import com.yehsung.aingcheck.core.rules.text.MessageNoticeText
import com.yehsung.aingcheck.core.stores.games.DuelReportTarget
import com.yehsung.aingcheck.core.stores.messages.MessagesFocusText
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.games.duel.DuelReportSheet
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.screens.settingscommon.AppearanceStore
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.NoSettingsActions
import com.yehsung.aingcheck.ui.screens.settingscommon.RepoScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenMemoryPrefs
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenScene
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenTestCollation
import com.yehsung.aingcheck.ui.screens.settingscommon.SettingsScreen
import com.yehsung.aingcheck.ui.screens.settingscommon.SettingsTags
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
class WP17FocusReportDesktopTest {
    private val art = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }

    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private fun frame(heightDp: Int, content: @Composable () -> Unit): @Composable () -> Unit = {
        CompositionLocalProvider(LocalScreenTicking provides false) {
            ScreenScene(false, art, Modifier.size(W.dp, heightDp.dp)) { modifier ->
                Box(modifier.background(AingTheme.colors.background)) { content() }
            }
        }
    }

    /** 스텁 서버 한 벌 — 내 집중 GET · set_focus_mode 응답(null = 함수 없음 404) · 정지 여부. */
    private class Rig(val h: ScreenHarness, val store: MessagesStore) {
        fun toggles(): List<RecordedRequest> = h.requests.filter { it.path == "/rest/v1/rpc/set_focus_mode" }
        fun profileWrites(): List<RecordedRequest> = h.requests.filter { it.path == "/rest/v1/profiles" && it.method != "GET" }
    }

    private fun TestScope.rig(
        myFocus: Boolean = true,
        toggleReply: (RecordedRequest) -> String? = { r -> """{"status":"ok","focus_mode":${r.bodyText.contains("true")}}""" },
        suspended: Boolean = false,
        mode: TestServerMode = TestServerMode.legacy,
    ): Rig {
        val history = """[{"id":"m-1","from_user":"$PEER","to_user":"${DemoFixtures.DEMO_USER}","body":"회의 자료 보셨어요?","created_at":null,"is_mine":false,""" +
            """"peer_user_id":"$PEER","peer_display_name":"민트","peer_avatar_url":null,"created_epoch":1789617900,"read_by_peer":null,"unread":false,"kind":"message"}]"""
        val h = ScreenHarness(this, DemoFixtures(DemoFixtures.base))
        h.serverMode = mode
        // 함수 없는 서버(toggleReply 가 null): 404 + PGRST202 '…schema cache'(운영 PostgREST 본문 모양).
        h.overrideStatus = { r -> if (r.rpcName == "set_focus_mode" && toggleReply(r) == null) 404 else null }
        h.override = { r ->
            when {
                r.rpcName == "set_focus_mode" -> toggleReply(r) ?: MISSING_FUNCTION
                r.rpcName == "message_history_with_pokes" -> history
                r.rpcName == "message_unread_summary" -> """{"status":"ok","total":0,"peers":[]}"""
                r.rpcName == "mark_conversation_read" -> """{"status":"ok","advanced":true,"unread":0,"poke_advanced":true,"poke_unread":0}"""
                r.rpcName == "message_page" -> "[]"
                r.rpcName == "app_user_directory" -> "[]"
                // 〔WP-19〕 `set_focus_mode` 가 실린 서버 묶음(G06)이어야 폰 집중 단추가 선다.
                r.rpcName == ServerModeFixtures.APP_BOOTSTRAP -> ServerModeFixtures.withServerBundle(ServerModeFixtures.appBootstrap(mode), ServerModeFixtures.FOCUS_BUNDLE)
                    .let { if (suspended) it.replace("\"suspended\":null", "\"suspended\":{\"until\":null,\"reason\":\"욕설\"}") else it }
                r.method == "GET" && r.path == "/rest/v1/profiles" && r.query.any { it.second == "focus_mode" } -> """[{"focus_mode":$myFocus}]"""
                else -> null
            }
        }
        h.signIn()
        advanceUntilIdle()
        val store = MessagesStore(h.context, h.storeScope, ScreenTestCollation, newLocalID = { "local-1" }, focusSendGate = true)
        store.appDidBecomeActive()
        store.conversationDidAppear(PEER, "warmup")
        advanceUntilIdle()
        store.conversationDidDisappear("warmup")
        advanceUntilIdle()
        return Rig(h, store)
    }

    // ---------------------------------------------------------------- ① 스냅숏

    /** 내 집중 중 대화: 입력줄 위 '집중을 끄면 보낼 수 있어요 [끄기]'. 기준선 = 같은 대화인데 함수 없는 서버(판 7 "맥에서 끄라" 한 줄). */
    @Test
    fun conversationFocusOffRowLight() = runTest {
        val scene = rig()
        val other = rig(toggleReply = { null })
        other.store.setMyFocusMode(false) // 404 PGRST202 → 함수 없음으로 접힌다
        advanceUntilIdle()
        assertEquals(false, other.store.focusToggleAvailable, "시험 조립: 기준선은 함수 없는 서버여야 한다")
        assertTrue(scene.store.showsFocusOffAction(PEER))
        W4cDesktopSnapshots.check(
            "screens/messages", "wp17-conversation-focus-off-light", W, CONVERSATION_H,
            frame(CONVERSATION_H) { ConversationScreen(scene.store, PEER, onBack = {}, composerState = rememberTextFieldState()) },
            frame(CONVERSATION_H) { ConversationScreen(other.store, PEER, onBack = {}, composerState = rememberTextFieldState()) },
            maxChangedFraction = 0.25,
        )
    }

    /** 정지된 계정의 신고 시트: 안내 + [제보하기]. 기준선 = 제보 문이 없는 조립(단추만 없다). */
    @Test
    fun suspendedReportSheetLight() = runTest {
        val r = rig(myFocus = false, suspended = true)
        assertTrue(r.h.context.serverGate.isSuspended, "시험 조립: 정지여야 한다")
        val target = MessagesReportTarget(PEER, "민트")
        W4cDesktopSnapshots.check(
            "screens/messages", "wp17-report-suspended-light", W, SHEET_H,
            frame(SHEET_H) { CompositionLocalProvider(LocalOpenFeedback provides {}) { MessagesReportSheet(r.store, target, onSent = {}, onClose = {}) } },
            frame(SHEET_H) { MessagesReportSheet(r.store, target, onSent = {}, onClose = {}) },
            // 단추 하나가 빠지면 시트 바탕(흰 판)도 그만큼 짧아진다 — 그 띠까지 바뀐 픽셀로 센다.
            maxChangedFraction = 0.2,
        )
    }

    // ---------------------------------------------------------------- ② 화면 → set_focus_mode

    @Test
    fun offButtonCallsSetFocusModeOnlyAndUnlocksTheComposer() = runTest {
        val r = rig()
        runComposeUiTest {
            setContent { frame(CONVERSATION_H) { ConversationScreen(r.store, PEER, onBack = {}, composerState = rememberTextFieldState("안녕")) }() }
            waitForIdle()
            onNodeWithText(MessagesFocusText.offPrompt).assertExists()
            onNodeWithText(MessageNoticeText.senderFocused).assertDoesNotExist()
            onNodeWithTag(MessagesFocusOffTags.BUTTON).performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(MessagesFocusOffTags.ROW).assertDoesNotExist()
        }
        assertEquals(listOf("""{"p_on":false}"""), r.toggles().map { it.bodyText })
        assertEquals(false, r.store.myFocusMode)
        assertEquals(emptyList(), r.profileWrites().map { it.path }, "집중을 profiles PATCH 로 썼다")
    }

    @Test
    fun listFocusLineHasOffButtonUntilTheFunctionIsMissing() = runTest {
        val r = rig()
        r.store.listDidAppear()
        advanceUntilIdle()
        runComposeUiTest {
            setContent { frame(LIST_H) { MessagesListScreen(r.store, onOpen = {}, onNewConversation = {}, onMegaphone = {}) }() }
            waitForIdle()
            onNodeWithTag(MessagesTags.LIST_FOCUS_NOTICE).assertExists()
            onNodeWithTag(MessagesFocusOffTags.BUTTON).assertExists()
        }
        // 함수 없는 서버: 같은 자리가 판 7 문장(단추 없음)으로 돌아간다.
        val missing = rig(toggleReply = { null })
        missing.store.setMyFocusMode(false)
        missing.store.listDidAppear()
        advanceUntilIdle()
        runComposeUiTest {
            setContent { frame(LIST_H) { MessagesListScreen(missing.store, onOpen = {}, onNewConversation = {}, onMegaphone = {}) }() }
            waitForIdle()
            onNodeWithTag(MessagesTags.LIST_FOCUS_NOTICE).assertExists()
            onNodeWithTag(MessagesFocusOffTags.BUTTON).assertDoesNotExist()
            onNodeWithText(MessageNoticeText.senderFocused).assertExists()
        }
    }

    @Test
    fun settingsSwitchTogglesThroughTheRpcAndHidesWhenMissing() = runTest {
        for (mode in listOf(TestServerMode.legacy, TestServerMode.group)) {
            val r = rig(myFocus = false, mode = mode)
            val me = r.h.meStore()
            r.store.focusSettingsDidAppear()
            advanceUntilIdle()
            runComposeUiTest {
                setContent { frame(TALL_H) { SettingsScreen(me, AppearanceStore(ScreenMemoryPrefs()), NoSettingsActions, scrollable = true, focus = r.store) }() }
                testScheduler.advanceUntilIdle()
                waitForIdle()
                onNodeWithTag(SettingsTags.FOCUS_MODE).performScrollTo()
                onNodeWithText(MessagesFocusText.settingsTitle).assertExists()
                onNodeWithText(MessagesFocusText.settingsDetail).assertDoesNotExist() // 꺼져 있을 때는 설명이 없다
                // 스위치(M3 Switch — 줄 안의 켜고 끄는 마디)를 누른다.
                onNode(hasAnyAncestor(hasTestTag(SettingsTags.FOCUS_MODE)) and isToggleable()).performClick()
                testScheduler.advanceUntilIdle()
                waitForIdle()
                // 켜면 바로 아래에 '나도 보낼 수 없어요' — 모르면 메시지가 고장 난 줄 안다.
                onNodeWithText(MessagesFocusText.settingsDetail).assertExists()
            }
            assertEquals(listOf("""{"p_on":true}"""), r.toggles().map { it.bodyText }, "$mode")
            assertEquals(true, r.store.myFocusMode)
            assertEquals(emptyList(), r.profileWrites().map { it.path })
        }
        // 기준선: 조립이 메시지 스토어를 넘기지 않으면(Windows) 줄이 없다 · 함수 없는 서버도 숨는다.
        val missing = rig(myFocus = false, toggleReply = { null })
        missing.store.setMyFocusMode(true)
        advanceUntilIdle()
        assertFalse(missing.store.showsFocusModeSwitch)
        val me = missing.h.meStore()
        runComposeUiTest {
            setContent { frame(TALL_H) { SettingsScreen(me, AppearanceStore(ScreenMemoryPrefs()), NoSettingsActions, scrollable = true, focus = missing.store) }() }
            waitForIdle()
            onNodeWithTag(SettingsTags.FOCUS_MODE).assertDoesNotExist()
        }
        runComposeUiTest {
            setContent { frame(TALL_H) { SettingsScreen(me, AppearanceStore(ScreenMemoryPrefs()), NoSettingsActions, scrollable = true) }() }
            waitForIdle()
            onNodeWithTag(SettingsTags.FOCUS_MODE).assertDoesNotExist()
        }
    }

    /**
     * 〔WP-17 검토〕 지금 탭 오른쪽 위 [집중](layout-B): 서면 내 집중을 묻고 그 값으로 선다 · 누르면 set_focus_mode 하나(켬 → 끔) · profiles PATCH 0 ·
     * 함수 없는 서버(PGRST202)면 숨는다. 기준선: 같은 스토어인데 함수가 있으면 선다(위) — 함수 유무 하나만 다르다.
     */
    @Test
    fun nowFocusButtonTogglesThroughTheRpcAndHidesWhenMissing() = runTest {
        val r = rig(myFocus = false)
        val before = r.h.requests.count { it.method == "GET" && it.path == "/rest/v1/profiles" && it.query.any { q -> q.second == "focus_mode" } }
        runComposeUiTest {
            setContent { frame(120) { MessagesFocusModeButton(r.store) }() }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithText(MessagesFocusText.buttonOff).assertExists()
            onNodeWithTag(MessagesFocusOffTags.NOW_BUTTON).performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithText(MessagesFocusText.buttonOn).assertExists()
            onNodeWithTag(MessagesFocusOffTags.NOW_BUTTON).performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithText(MessagesFocusText.buttonOff).assertExists()
        }
        val after = r.h.requests.count { it.method == "GET" && it.path == "/rest/v1/profiles" && it.query.any { q -> q.second == "focus_mode" } }
        assertTrue(after > before, "단추가 서면서 내 집중을 묻지 않았다")
        assertEquals(listOf("""{"p_on":true}""", """{"p_on":false}"""), r.toggles().map { it.bodyText })
        assertEquals(false, r.store.myFocusMode)
        assertEquals(emptyList(), r.profileWrites().map { it.path }, "집중을 profiles PATCH 로 썼다")

        val missing = rig(myFocus = false, toggleReply = { null })
        runComposeUiTest {
            setContent { frame(120) { MessagesFocusModeButton(missing.store) }() }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(MessagesFocusOffTags.NOW_BUTTON).performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(MessagesFocusOffTags.NOW_BUTTON).assertDoesNotExist()
        }
        assertFalse(missing.store.showsFocusModeSwitch)
        assertEquals(1, missing.toggles().size)
    }

    // ---------------------------------------------------------------- ③ 정지 → 제보 탭

    @Test
    fun suspendedReportSheetsOpenFeedbackInsteadOfTheForm() = runTest {
        val r = rig(myFocus = false, suspended = true)
        var opened = 0
        var closed = 0
        runComposeUiTest {
            setContent {
                frame(SHEET_H) {
                    CompositionLocalProvider(LocalOpenFeedback provides { opened += 1 }) {
                        MessagesReportSheet(r.store, MessagesReportTarget(PEER, "민트"), onSent = {}, onClose = { closed += 1 })
                    }
                }()
            }
            waitForIdle()
            onNodeWithTag(SuspendedReportTags.PANEL).assertExists()
            onNodeWithText(BlockReportText.reportSuspended).assertExists()
            onNodeWithTag(MessagesTags.REPORT_SUBMIT).assertDoesNotExist()
            onNodeWithTag(SuspendedReportTags.OPEN_FEEDBACK).performClick()
            waitForIdle()
        }
        assertEquals(1, opened)
        assertEquals(1, closed, "[제보하기] 가 시트를 닫지 않았다")
        // 대결 신고 시트도 같은 판.
        runComposeUiTest {
            setContent { frame(SHEET_H) { DuelReportSheet(r.store, DuelReportTarget.match(PEER, "민트", null), onSent = {}, onClose = {}) }() }
            waitForIdle()
            onNodeWithTag(SuspendedReportTags.PANEL).assertExists()
        }
        assertTrue(r.h.requests.none { it.path.endsWith("/report_content") || it.path.endsWith("/report_target") }, "정지된 계정이 신고를 보냈다")
        // 기준선: 정지가 아니면 사유 · [신고 보내기] 가 선다.
        val open = rig(myFocus = false)
        runComposeUiTest {
            setContent { frame(SHEET_H) { MessagesReportSheet(open.store, MessagesReportTarget(PEER, "민트"), onSent = {}, onClose = {}) }() }
            waitForIdle()
            onNodeWithTag(SuspendedReportTags.PANEL).assertDoesNotExist()
            onNodeWithTag(MessagesTags.REPORT_SUBMIT).assertExists()
        }
    }

    companion object {
        const val MISSING_FUNCTION = """{"code":"PGRST202","message":"Could not find the function public.set_focus_mode(p_on) in the schema cache"}"""
        const val PEER = "d0000000-0000-4000-8000-0000000000a1"
        const val W = 380
        const val CONVERSATION_H = 640
        const val SHEET_H = 520
        const val LIST_H = 520
        const val TALL_H = 900
    }
}
