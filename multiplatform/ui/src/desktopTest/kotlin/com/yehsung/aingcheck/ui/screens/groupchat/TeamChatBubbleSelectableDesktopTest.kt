// 〔판 13 · 대화방 손보기 1·2·3 — HANDOFF-대화방-손보기.md 안드로이드 절〕 그룹 대화방 글 말풍선을 1:1 과 같은 부품(고르기 칸 · 서식 · 링크)으로 바꿨다.
// 스텁 서버(ScreenHarness — group 모드)로 방을 그려 잰다:
//  ① 링크가 1:1 처럼 그려진다. 굵게(**) · 제목(#)은 서버 스위치 `chat_group_format` 이 켜졌을 때만(#d_CJxxRfAyalfw — 계약 MARKDOWN-SWITCH):
//     키 없음 · false · 문자열 "true" · 앱 시작 때 app_bootstrap 실패 = 꺼짐(기호 글자 그대로) · 켬 = 굵게 · 제목 · 켠 뒤 서버가 끄면 다음 그리기부터 글자째
//  ② 링크 글자를 한 번 누르면 그 주소를 연다(여는 문 = LocalUriHandler)
//  ③ TalkBack 동작: 남의 글 [복사] · 링크마다 '링크 열기: …' · [신고] · [차단] / 내 글 [복사] · 링크 — 사진 설명 글도 같다
//  ④ 글 말풍선을 길게 눌러도 예전 드롭다운이 서지 않는다(길게 누르기 = 글 고르기 · 메뉴는 시스템 도구 막대 — 기기 시험이 본다)
//  ⑤ 운영자가 가린 글은 예전 메뉴 그대로([차단])
package com.yehsung.aingcheck.ui.screens.groupchat

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.platform.UriHandler
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.ComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.click
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.text.TeamChatText
import com.yehsung.aingcheck.core.session.app.ServerGate
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.screens.groups.TeamChatTags
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.RepoScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenScene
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
class TeamChatBubbleSelectableDesktopTest {
    private val art = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }
    private val me = DemoFixtures.DEMO_USER

    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private class RecordingUri : UriHandler {
        val opened = mutableListOf<String>()
        override fun openUri(uri: String) {
            opened += uri
        }
    }

    private fun card(id: String, name: String) =
        """{"user_id":"$id","display_name":"$name","avatar_url":null,"character":"fox","status_message":null,"focus_mode":null,"center":null,"badge":null}"""

    private fun line(id: Long, from: String, body: String, hidden: Boolean = false, photo: String = "null") =
        """{"message_id":$id,"from":$from,"from_deleted":false,"body":"$body","photo":$photo,"created_at":"2026-12-01T00:0$id:00Z","hidden":$hidden}"""

    private val page: String by lazy {
        val ga = card(OTHER, "가나")
        val mine = card(me, "나")
        val photo = """{"path":"$U1/$U2/$U3.jpg","width":640,"height":480}"""
        """{"status":"ok","items":[""" + listOf(
            line(1, ga, "**회의** 자료는 https://docs.example/a 에 있어요"),
            line(2, mine, "좋아요 [시안](https://figma.example/x) 볼게요"),
            line(3, ga, "나쁜 말", hidden = true),
            line(4, ga, "사진 설명 https://c.example/p", photo = photo),
            line(5, ga, "# 공지\\n오늘 **회의** https://docs.example/b"),
        ).joinToString(",") + """],"next":null}"""
    }

    private lateinit var h: ScreenHarness

    /**
     * [bootstrap] = 이번 실행의 `app_bootstrap` 응답(null = 하네스 기본 group 본문 — 스위치 키 없음). [bootstrapFails] = 앱 시작 때 그 호출이 500.
     * 지난 실행 저장본(group · 스위치 켬일 수도 있음)은 늘 깔아 둔다 — 저장본으로는 굵게를 켜지 않아야 한다(계약 §2-2).
     */
    private fun TestScope.room(bootstrap: String? = null, bootstrapFails: Boolean = false, cached: String = ServerModeFixtures.appBootstrapGroup): TeamChatStore {
        h = ScreenHarness(this, DemoFixtures(DemoFixtures.me), scenario = "me")
        h.serverMode = TestServerMode.group
        h.prefs.putString(ServerGate.STORE_KEY, """{"user_id":"$me","bootstrap":$cached}""")
        if (bootstrapFails) h.overrideStatus = { r -> if (r.rpcName == ServerModeFixtures.APP_BOOTSTRAP) 500 else null }
        h.override = { r ->
            when (r.rpcName) {
                ServerModeFixtures.APP_BOOTSTRAP -> if (bootstrapFails) """{"code":"XX000","message":"boom","details":null,"hint":null}""" else bootstrap
                ServerModeFixtures.TEAM_MINE ->
                    """{"status":"ok","mode":"group","teams":[{"team_id":"team-1","name":"아잉 데모팀","role":"member","visibility":"public","join_policy":"open",""" +
                        """"admin_managed":false,"member_count":3,"member_cap":50,"weekly_goal_hours":40,"joined_at":"2026-12-01T03:00:00+00:00",""" +
                        """"prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},"invite":null,"pending_requests":0,"chat_unread":0}],"requests_out":[]}"""
                "team_chat_page" -> page
                "team_chat_mark_read" -> """{"status":"ok"}"""
                "team_chat_unread" -> """{"status":"ok","items":[]}"""
                else -> null
            }
        }
        val groups = GroupsStore(h.context, h.storeScope)
        val store = TeamChatStore(h.context, groups, h.storeScope)
        h.signIn()
        advanceUntilIdle()
        return store
    }

    private fun ComposeUiTest.show(store: TeamChatStore, uri: UriHandler, scope: TestScope) {
        setContent {
            CompositionLocalProvider(LocalScreenTicking provides false, LocalUriHandler provides uri) {
                ScreenScene(false, art, Modifier) { Box(Modifier.size(390.dp, 900.dp)) { TeamChatRoomScreen(store, "team-1", onBack = {}) } }
            }
        }
        scope.testScheduler.advanceUntilIdle()
        waitForIdle()
        onNodeWithTag(TeamChatTags.text(1)).assertExists()
    }

    private fun ComposeUiTest.actionLabels(messageID: Long): List<String> =
        onNodeWithTag(TeamChatTags.text(messageID)).fetchSemanticsNode().config.getOrNull(SemanticsActions.CustomActions).orEmpty().map { it.label }

    private fun ComposeUiTest.runAction(messageID: Long, label: String) {
        val action = onNodeWithTag(TeamChatTags.text(messageID)).fetchSemanticsNode().config[SemanticsActions.CustomActions].first { it.label == label }
        runOnIdle { action.action() }
        waitForIdle()
    }

    private fun ComposeUiTest.shownText(messageID: Long): String =
        onNodeWithTag(TeamChatTags.text(messageID)).fetchSemanticsNode().config.getOrNull(SemanticsProperties.Text).orEmpty().joinToString("") { it.text }

    /** 말풍선 글에 굵은 글자 구간이 있는가(제목 줄도 굵게 그린다). */
    private fun ComposeUiTest.boldShown(messageID: Long): Boolean =
        onNodeWithTag(TeamChatTags.text(messageID)).fetchSemanticsNode().config.getOrNull(SemanticsProperties.Text).orEmpty()
            .any { text -> text.spanStyles.any { (it.item.fontWeight?.weight ?: 0) >= FontWeight.Bold.weight } }

    // 없으면(판 13 첫 커밋 ead00a34 — 늘 켬): 안드로이드만 굵게 · 제목으로 보이고 맥 · 아이폰은 '**' · '#' 기호째 보인다(켜는 날이 갈린다).
    @Test
    fun boldAndHeadingsWaitForTheServerSwitch() = runTest {
        val off = "**회의** 자료는 https://docs.example/a 에 있어요"
        val headingOff = "# 공지\n오늘 **회의** https://docs.example/b"
        val on = ServerModeFixtures.withChatGroupFormat(ServerModeFixtures.appBootstrapGroup, "true")
        // 꺼짐 세 가지: 서버 칸 false · boolean 아닌 값 · 앱 시작 때 app_bootstrap 실패(지난 실행 저장본은 '켬'이어도 쓰지 않는다).
        for ((name, store) in listOf(
            "false" to room(ServerModeFixtures.withChatGroupFormat(ServerModeFixtures.appBootstrapGroup, "false")),
            "문자열 \"true\"" to room(ServerModeFixtures.withChatGroupFormat(ServerModeFixtures.appBootstrapGroup, "\"true\"")),
            "app_bootstrap 실패 · 저장본 켬" to room(bootstrapFails = true, cached = on),
        )) {
            runComposeUiTest {
                show(store, RecordingUri(), this@runTest)
                assertEquals(off, shownText(1), "$name: 꺼짐이어야 한다")
                assertEquals(headingOff, shownText(5), "$name: 꺼짐이어야 한다")
                assertFalse(boldShown(1) || boldShown(5), "$name: 꺼짐인데 굵게를 그렸다")
                // 링크 · TalkBack 동작은 스위치와 상관없다.
                assertEquals(listOf(TeamChatText.copyAction, "링크 열기: https://docs.example/a", TeamChatText.reportAction, TeamChatText.blockAction), actionLabels(1))
            }
        }

        // 켬 — 그룹 말풍선만 굵게 · 제목.
        val store = room(on)
        assertTrue(h.context.serverGate.state.bootstrapIsFresh)
        runComposeUiTest {
            show(store, RecordingUri(), this@runTest)
            assertEquals("회의 자료는 https://docs.example/a 에 있어요", shownText(1))
            assertEquals("공지\n오늘 회의 https://docs.example/b", shownText(5))
            assertTrue(boldShown(1) && boldShown(5), "스위치가 켜졌는데 굵게 · 제목을 그리지 않았다")
            assertEquals(listOf(TeamChatText.copyAction, "링크 열기: https://docs.example/b", TeamChatText.reportAction, TeamChatText.blockAction), actionLabels(5))

            // 서버가 다시 끄면(다음 app_bootstrap) 이미 그려 둔 말풍선도 다음 그리기부터 글자째(계약 §2-5).
            val current = h.context.serverGate.state.bootstrap!!
            runOnIdle { h.context.serverGate.applyBootstrap(me, current.copy(features = current.features!!.copy(chatGroupFormat = false))) }
            waitForIdle()
            assertEquals(off, shownText(1))
            assertEquals(headingOff, shownText(5))
            assertFalse(boldShown(1))
        }
    }

    // 없으면(예전 평범한 Text 말풍선): '**회의**' 기호가 글자째 보이고 · 링크가 눌리지 않고 · 말풍선에 TalkBack 동작이 없다.
    @Test
    fun groupTextBubbleDrawsFormattingOpensLinksAndCarriesActions() = runTest {
        val store = room()
        val uri = RecordingUri()
        runComposeUiTest {
            show(store, uri, this@runTest)

            // ① 스위치 키 없는 서버(기본) — 굵게 기호는 글자 그대로, 링크는 링크. 꼬리표는 [글](주소)에만 붙는다.
            assertEquals("**회의** 자료는 https://docs.example/a 에 있어요", shownText(1))
            assertFalse(boldShown(1), "스위치가 꺼졌는데 굵게를 그렸다")
            assertEquals("좋아요 시안 (figma.example) 볼게요", shownText(2))

            // ② 링크 글자를 한 번 누르면 연다(글자 배치에서 'docs' 자리를 찾아 누른다).
            val inner = onNode(hasAnyAncestor(hasTestTag(TeamChatTags.text(1))) and hasText("회의", substring = true), useUnmergedTree = true)
            val layouts = mutableListOf<TextLayoutResult>()
            inner.fetchSemanticsNode().config[SemanticsActions.GetTextLayoutResult].action!!.invoke(layouts)
            val layout = layouts.single()
            val at = layout.layoutInput.text.text.indexOf("docs")
            assertTrue(at > 0, "배치 글에 링크가 없다: ${layout.layoutInput.text.text}")
            val box = layout.getBoundingBox(at + 1)
            inner.performTouchInput { click(Offset(box.center.x, box.center.y)) }
            waitForIdle()
            assertEquals(listOf("https://docs.example/a"), uri.opened)
            // 링크 밖 글자를 누르면 아무 데도 열지 않는다.
            val plain = layout.getBoundingBox(layout.layoutInput.text.text.indexOf("자료") + 1)
            inner.performTouchInput { click(Offset(plain.center.x, plain.center.y)) }
            waitForIdle()
            assertEquals(1, uri.opened.size)

            // ③ TalkBack 동작 — 남의 글 · 내 글 · 사진 설명 글.
            assertEquals(listOf(TeamChatText.copyAction, "링크 열기: https://docs.example/a", TeamChatText.reportAction, TeamChatText.blockAction), actionLabels(1))
            assertEquals(listOf(TeamChatText.copyAction, "링크 열기: 시안 (figma.example)"), actionLabels(2))
            assertEquals(listOf(TeamChatText.copyAction, "링크 열기: https://c.example/p", TeamChatText.reportAction, TeamChatText.blockAction), actionLabels(4))
            runAction(2, "링크 열기: 시안 (figma.example)")
            assertEquals("https://figma.example/x", uri.opened.last())
            runAction(4, TeamChatText.reportAction)
            assertTrue(onAllNodesWithTag(TeamChatTags.REPORT_SHEET, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty(), "[신고] 동작이 신고 시트를 열지 않았다")
        }
    }

    // 없으면: 길게 누르기가 예전 드롭다운([복사] · [신고] · [차단])을 띄워 글자를 고를 수 없다 — 또는 가린 글의 [차단] 메뉴까지 사라진다.
    @Test
    fun longPressOnTextSelectsInsteadOfTheOldMenuButHiddenKeepsIt() = runTest {
        val store = room()
        runComposeUiTest {
            show(store, RecordingUri(), this@runTest)
            onNodeWithTag(TeamChatTags.text(1)).performTouchInput { longClick() }
            waitForIdle()
            assertTrue(onAllNodesWithText(TeamChatText.blockAction).fetchSemanticsNodes().isEmpty(), "글 말풍선에 예전 드롭다운이 섰다")
            assertTrue(onAllNodesWithText(TeamChatText.copyAction).fetchSemanticsNodes().isEmpty(), "글 말풍선에 예전 드롭다운이 섰다")

            // 가린 글(운영자) — 고르기 칸이 아니고 예전 메뉴([차단]만)가 그대로 선다.
            assertTrue(onAllNodesWithTag(TeamChatTags.text(3)).fetchSemanticsNodes().isEmpty(), "가린 글이 고르기 칸이 됐다")
            onNodeWithText(TeamChatText.hiddenBody).performTouchInput { longClick() }
            waitForIdle()
            assertTrue(onAllNodesWithText(TeamChatText.blockAction).fetchSemanticsNodes().isNotEmpty(), "가린 글의 [차단] 메뉴가 사라졌다")
            assertFalse(onAllNodesWithText(TeamChatText.copyAction).fetchSemanticsNodes().isNotEmpty(), "가린 글에 [복사]가 섰다")
        }
    }

    private companion object {
        const val OTHER = "22222222-2222-4222-8222-222222222222"
        const val U1 = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"
        const val U2 = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
        const val U3 = "cccccccc-cccc-4ccc-8ccc-cccccccccccc"
    }
}
