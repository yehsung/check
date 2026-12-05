// 〔판 13 · 대화방 손보기 1·2·3 — HANDOFF-대화방-손보기.md 안드로이드 절〕 그룹 대화방 글 말풍선 = 1:1 과 같은 부품. 에뮬레이터(창 없이 띄운 것)에서
// 진짜 손가락 · 진짜 시스템 도구 막대로 잰다(스텁 서버 — 운영 호출 없음). 찍은 PNG 는 앱 외부 파일 폴더 evidence/ 에 둔다.
//  ① 굵게 · 링크가 그려지고 링크 글자를 누르면 그 주소를 연다(여는 문 = LocalUriHandler — 시험은 기록만 한다)
//  ② 남의 글을 길게 누르면 낱말이 골라지고 막대에 [복사] · [신고] · [차단] — [차단]을 누르면 차단 확인이 뜬다
//  ③ 내 글을 길게 누르면 [복사]는 있고 [신고] · [차단]은 없다
//  ④ [모두 선택] → [복사]: 붙여넣기판에 서식 기호 없는 글(링크는 실제 주소째)
//  ⑤ 사진에 붙은 설명 글도 같은 고르기 칸([신고] · [차단])
package com.yehsung.aingcheck.android.screens.groupchat

import android.content.ClipboardManager
import android.content.Context
import android.graphics.Bitmap
import androidx.activity.ComponentActivity
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.platform.UriHandler
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.click
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.text.TextLayoutResult
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.yehsung.aingcheck.android.screens.messages.TextToolbarProbe
import com.yehsung.aingcheck.core.rules.text.BlockReportText
import com.yehsung.aingcheck.core.rules.text.TeamChatText
import com.yehsung.aingcheck.core.session.app.ServerGate
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.screens.groupchat.TeamChatRoomScreen
import com.yehsung.aingcheck.ui.screens.groups.TeamChatTags
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(AndroidJUnit4::class)
class TeamChatBubbleSelectionDeviceTest {
    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()

    private class RecordingUri : UriHandler {
        val opened = mutableListOf<String>()
        override fun openUri(uri: String) {
            opened += uri
        }
    }

    @Test
    fun groupBubblesSelectCopyOpenLinksAndKeepReportAndBlock() {
        val scope = TestScope()
        val h = ScreenHarness(scope, DemoFixtures(emptyList()))
        h.serverMode = TestServerMode.group
        h.prefs.putString(ServerGate.STORE_KEY, """{"user_id":"$ME","bootstrap":${ServerModeFixtures.appBootstrapGroup}}""")
        h.override = { r ->
            when (r.rpcName) {
                ServerModeFixtures.TEAM_MINE -> TEAM_MINE
                "team_chat_page" -> PAGE
                "team_chat_mark_read" -> """{"status":"ok"}"""
                "team_chat_unread" -> """{"status":"ok","items":[]}"""
                else -> null
            }
        }
        val groups = GroupsStore(h.context, h.storeScope)
        val store = TeamChatStore(h.context, groups, h.storeScope)
        instrumentation.runOnMainSync { h.signIn(ME) }
        pump(scope)
        val uri = RecordingUri()
        show(uri) { TeamChatRoomScreen(store, TEAM, onBack = {}) }
        pump(scope)
        compose.waitUntil(15_000) { exists(TeamChatTags.text(1)) && exists(TeamChatTags.text(4)) }
        settle()
        shot("group-bubble-1-formatted")

        // ① 링크 글자를 누르면 연다 · 링크 밖 글자는 아무 일 없다.
        val (inner, layout) = textOf(1, "회의")
        val text = layout.layoutInput.text.text
        // 서버 스위치 chat_group_format 키 없음(하네스 기본) = 꺼짐 — 굵게 기호는 글자 그대로, 링크는 링크(#d_CJxxRfAyalfw · 켬은 GroupChatFormatSwitchDeviceTest).
        assertEquals("꺼짐인데 굵게를 그렸다", "**회의** 자료는 https://docs.example/a 에 있어요", text)
        inner.performTouchInput { click(layout.getBoundingBox(text.indexOf("docs") + 1).center) }
        settle()
        assertEquals(listOf("https://docs.example/a"), uri.opened)
        inner.performTouchInput { click(layout.getBoundingBox(text.indexOf("자료") + 1).center) }
        settle()
        assertEquals(1, uri.opened.size)

        // ② 남의 글 길게 누르기 → 낱말 고르기 + 막대 [복사] · [신고] · [차단]
        inner.performTouchInput { longClick(layout.getBoundingBox(text.indexOf("자료") + 1).center, durationMillis = 1_000) }
        settle()
        assertTrue("남의 글 막대에 [차단]이 없다: ${TextToolbarProbe.labels(instrumentation)}", TextToolbarProbe.waitFor(instrumentation, setOf(TeamChatText.blockAction)))
        assertTrue(TextToolbarProbe.has(instrumentation, TextToolbarProbe.COPY))
        assertTrue(TextToolbarProbe.has(instrumentation, TeamChatText.reportAction))
        settle()
        shot("group-bubble-2-toolbar-others")
        // [차단]을 누르면 막대가 닫히고 차단 확인이 뜬다.
        assertTrue(TextToolbarProbe.click(instrumentation, TeamChatText.blockAction))
        compose.waitUntil(5_000) { compose.onAllNodesWithText(BlockReportText.blockConfirmTitle("새벽코더"), useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty() }
        settle()
        shot("group-bubble-3-block-confirm")
        instrumentation.sendKeyDownUpSync(android.view.KeyEvent.KEYCODE_BACK)
        compose.waitUntil(5_000) { compose.onAllNodesWithText(BlockReportText.blockConfirmTitle("새벽코더"), useUnmergedTree = true).fetchSemanticsNodes().isEmpty() }
        settle()

        // ③ 내 글 → [복사]는 있고 [신고] · [차단]은 없다.
        val (mine, mineLayout) = textOf(2, "좋아요")
        mine.performTouchInput { longClick(mineLayout.getBoundingBox(1).center, durationMillis = 1_000) }
        settle()
        assertTrue("내 글 막대가 뜨지 않았다: ${TextToolbarProbe.labels(instrumentation)}", TextToolbarProbe.waitFor(instrumentation, TextToolbarProbe.COPY))
        settle()
        assertFalse("내 글에 [신고]가 섰다", TextToolbarProbe.has(instrumentation, TeamChatText.reportAction))
        assertFalse("내 글에 [차단]이 섰다", TextToolbarProbe.has(instrumentation, TeamChatText.blockAction))
        shot("group-bubble-4-toolbar-mine")

        // ④ [모두 선택] → [복사]: 서식 기호 없이 · [글](주소)는 실제 주소째.
        assertTrue("[모두 선택]이 없다: ${TextToolbarProbe.labels(instrumentation)}", TextToolbarProbe.click(instrumentation, TextToolbarProbe.SELECT_ALL))
        assertTrue(TextToolbarProbe.waitFor(instrumentation, TextToolbarProbe.COPY))
        settle()
        assertTrue(TextToolbarProbe.click(instrumentation, TextToolbarProbe.COPY))
        settle()
        // 코어 ChatMarkdownCopy 규칙(1:1 · 맥 · 아이폰과 한 함수): 꼬리표 '(figma.example)' 대신 실제 주소.
        assertEquals("좋아요 시안 (https://figma.example/x) 볼게요", clip())

        // ⑤ 사진 설명 글도 고르기 칸 — [신고] · [차단]. 앞 고르기는 빈 곳을 눌러 걷고 시작한다(뒤로 가기는 막대가 없으면 화면을 닫는다).
        tapEmpty()
        TextToolbarProbe.waitFor(instrumentation, TextToolbarProbe.COPY, shown = false, timeoutMillis = 3_000)
        val (caption, captionLayout) = textOf(4, "사진")
        caption.performTouchInput { longClick(captionLayout.getBoundingBox(1).center, durationMillis = 1_000) }
        settle()
        assertTrue("사진 설명 막대에 [신고]가 없다: ${TextToolbarProbe.labels(instrumentation)}", TextToolbarProbe.waitFor(instrumentation, setOf(TeamChatText.reportAction)))
        assertTrue(TextToolbarProbe.has(instrumentation, TeamChatText.blockAction))
        settle()
        shot("group-bubble-5-caption-toolbar")
        tapEmpty()
    }

    /** 목록 위쪽 빈 자리(방 안내 줄 근처)를 한 번 누른다 — 고르기를 걷는다. */
    private fun tapEmpty() {
        compose.onAllNodes(androidx.compose.ui.test.hasScrollToIndexAction())[0].performTouchInput { click(Offset(centerX, top + 24f)) }
        settle()
    }

    // ---------------------------------------------------------------- 공용

    private fun textOf(messageID: Long, contains: String): Pair<androidx.compose.ui.test.SemanticsNodeInteraction, TextLayoutResult> {
        val node = compose.onNode(hasAnyAncestor(hasTestTag(TeamChatTags.text(messageID))) and hasText(contains, substring = true), useUnmergedTree = true)
        val layouts = mutableListOf<TextLayoutResult>()
        node.fetchSemanticsNode().config[SemanticsActions.GetTextLayoutResult].action!!.invoke(layouts)
        return node to layouts.single()
    }

    private fun clip(): String? {
        var text: String? = null
        instrumentation.runOnMainSync {
            val cm = instrumentation.targetContext.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
            text = cm.primaryClip?.getItemAt(0)?.text?.toString()
        }
        return text
    }

    private fun show(uri: UriHandler, content: @androidx.compose.runtime.Composable () -> Unit) {
        compose.runOnUiThread {
            compose.activity.enableEdgeToEdge()
            @Suppress("DEPRECATION")
            compose.activity.window.setSoftInputMode(android.view.WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE)
        }
        compose.setContent {
            AingTheme(dark = false) {
                CompositionLocalProvider(LocalScreenTicking provides false, LocalUriHandler provides uri) {
                    Box(Modifier.fillMaxSize().background(AingTheme.colors.background).systemBarsPadding()) { content() }
                }
            }
        }
    }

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
        Thread.sleep(400)
        val bitmap = requireNotNull(instrumentation.uiAutomation.takeScreenshot()) { "화면을 찍지 못했다" }
        val dir = File(instrumentation.targetContext.getExternalFilesDir(null), "evidence").apply { mkdirs() }
        File(dir, "$name.png").outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        println("AINGCHECK-EVIDENCE ${File(dir, "$name.png").path}")
    }

    private companion object {
        const val ME = DemoFixtures.DEMO_USER
        const val TEAM = "team-1"
        const val FRIEND_ID = "a1111111-1111-4111-8111-111111111111"
        const val U1 = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"
        const val U2 = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
        const val U3 = "cccccccc-cccc-4ccc-8ccc-cccccccccccc"

        val TEAM_MINE =
            """{"status":"ok","mode":"group","teams":[{"team_id":"$TEAM","name":"소마","role":"member","visibility":"public","join_policy":"open",""" +
                """"admin_managed":false,"member_count":80,"member_cap":80,"weekly_goal_hours":40,"joined_at":"2026-09-01T03:00:00+00:00",""" +
                """"prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},"invite":null,"pending_requests":0,"chat_unread":0}],"requests_out":[]}"""

        private fun card(id: String, name: String) =
            """{"user_id":"$id","display_name":"$name","avatar_url":null,"character":"aing","status_message":null,"focus_mode":null,"center":null,"badge":null}"""

        private fun line(id: Long, from: String, body: String, photo: String = "null") =
            """{"message_id":$id,"from":$from,"from_deleted":false,"body":"$body","photo":$photo,"created_at":"2026-09-16T12:0$id:00Z","hidden":false}"""

        /** 서버처럼 최신부터. 1 남의 글(굵게 · 맨 주소) · 2 내 글([글](주소)) · 3 남의 글 · 4 남의 사진 + 설명 글. */
        val PAGE: String = run {
            val friend = card(FRIEND_ID, "새벽코더")
            val mine = card(ME, "나")
            val photo = """{"path":"$U1/$U2/$U3.jpg","width":640,"height":480}"""
            val lines = listOf(
                line(1, friend, "**회의** 자료는 https://docs.example/a 에 있어요"),
                line(2, mine, "좋아요 [시안](https://figma.example/x) 볼게요"),
                line(3, friend, "javascript:alert(1) 은 링크가 아니에요"),
                line(4, friend, "사진 설명이에요", photo = photo),
            ).reversed()
            """{"status":"ok","items":[""" + lines.joinToString(",") + """],"next":null}"""
        }
    }
}
