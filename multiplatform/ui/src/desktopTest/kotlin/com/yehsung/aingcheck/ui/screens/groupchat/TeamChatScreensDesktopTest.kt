// 계약: server-contract.md §3-6 · §1-11 · §13-6 I · §13-7 (g1) · 화면 자리 layout-B.md(B안)
// 〔판 10 · WP-12〕 대화방 화면을 스텁 서버(ScreenHarness — group 모드)로 그려 본다: 방(탈퇴 · 가림 · 사진 자리 · 내 글 · 안내 줄 · 알림 끔 표시) ·
// 메시지 탭 맨 위 절(안 읽은 수 · 회색 배지 · 미리보기) · 조립 배선(주석을 걷고 잰 소스 계약). 그림 골든이 아니라 글자 · 표식으로 잰다.
package com.yehsung.aingcheck.ui.screens.groupchat

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.text.TeamChatText
import com.yehsung.aingcheck.core.session.app.ServerGate
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.screens.groups.TeamChatEntryButton
import com.yehsung.aingcheck.ui.screens.groups.TeamChatListSection
import com.yehsung.aingcheck.ui.screens.groups.TeamChatTags
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.RepoScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenScene
import com.yehsung.aingcheck.ui.theme.SwiftStyleComments
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import java.io.File
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
class TeamChatScreensDesktopTest {
    private val art = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }
    private val me = DemoFixtures.DEMO_USER
    private val other = "22222222-2222-4222-8222-222222222222"

    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private fun ComposeUiTest.show(content: @Composable () -> Unit) {
        setContent { ScreenScene(false, art, Modifier) { Box(Modifier.size(380.dp, 900.dp)) { content() } } }
    }

    private fun teamMine(chatMuted: Boolean) =
        """{"status":"ok","mode":"group","teams":[{"team_id":"team-1","name":"아잉 데모팀","role":"member","visibility":"public","join_policy":"open",""" +
            """"admin_managed":false,"member_count":3,"member_cap":50,"weekly_goal_hours":40,"joined_at":"2026-12-01T03:00:00+00:00",""" +
            """"prefs":{"show_work":true,"notify_muted":false,"chat_muted":$chatMuted,"celebrate":true},"invite":null,"pending_requests":0,"chat_unread":0}],"requests_out":[]}"""

    private val page =
        """{"status":"ok","items":[""" +
            """{"message_id":1,"from":null,"from_deleted":true,"body":"잘 지내요","photo":null,"created_at":"2026-12-01T00:00:01Z","hidden":false},""" +
            """{"message_id":2,"from":{"user_id":"$other","display_name":"가나","avatar_url":null,"character":"fox","status_message":null,"focus_mode":null,"center":null,"badge":null},"from_deleted":false,"body":"나쁜 말","photo":null,"created_at":"2026-12-01T00:00:02Z","hidden":true},""" +
            """{"message_id":3,"from":{"user_id":"$other","display_name":"가나","avatar_url":null,"character":"fox","status_message":null,"focus_mode":null,"center":null,"badge":null},"from_deleted":false,"body":null,"photo":{"path":"u1/f1.jpg","width":640,"height":480},"created_at":"2026-12-01T00:00:03Z","hidden":false},""" +
            """{"message_id":4,"from":{"user_id":"$me","display_name":"나","avatar_url":null,"character":"aing","status_message":null,"focus_mode":null,"center":null,"badge":null},"from_deleted":false,"body":"내 글이에요","photo":null,"created_at":"2026-12-01T00:00:04Z","hidden":false}""" +
            """],"next":null}"""

    private class Rig(val h: ScreenHarness, val groups: GroupsStore, val store: TeamChatStore)

    private fun TestScope.rig(override: (RecordedRequest, Boolean) -> String? = { _, _ -> null }, muted: () -> Boolean = { false }): Rig {
        val h = ScreenHarness(this, DemoFixtures(DemoFixtures.me), scenario = "me")
        h.serverMode = TestServerMode.group
        h.prefs.putString(ServerGate.STORE_KEY, """{"user_id":"$me","bootstrap":${ServerModeFixtures.appBootstrapGroup}}""")
        h.override = { r ->
            when (r.rpcName) {
                ServerModeFixtures.TEAM_MINE -> teamMine(muted())
                "team_chat_page" -> page
                "team_chat_mark_read" -> """{"status":"ok"}"""
                "team_chat_unread" -> """{"status":"ok","items":[{"team_id":"team-1","unread":4,"last":{"message_id":3,"from_display_name":"가나","preview":"사진"}}]}"""
                else -> override(r, muted())
            }
        }
        val groups = GroupsStore(h.context, h.storeScope)
        val store = TeamChatStore(h.context, groups, h.storeScope)
        h.signIn()
        return Rig(h, groups, store)
    }

    // 없으면: 탈퇴한 사람 글이 빈 이름으로 · 가린 글이 본문 그대로 · 모양 틀린 사진이 오류 띠로 · 안내 줄 없이 그려진다.
    @Test
    fun roomDrawsDeletedHiddenPhotoPlaceholderAndNotes() = runTest {
        val r = rig()
        advanceUntilIdle()
        runComposeUiTest {
            show { TeamChatRoomScreen(r.store, "team-1", onBack = {}) }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(TeamChatTags.ROOM_SCREEN).assertExists()
            onNodeWithText("아잉 데모팀").assertExists()
            onNodeWithText(TeamChatText.deletedUser).assertExists()
            onNodeWithText("잘 지내요").assertExists()
            onNodeWithText(TeamChatText.hiddenBody).assertExists()
            onNodeWithText("나쁜 말").assertDoesNotExist()
            onNodeWithText(TeamChatText.photoRefused).assertExists()
            onNodeWithText("내 글이에요").assertExists()
            onNodeWithText(TeamChatText.joinedOnlyNote).assertExists()
            onNodeWithText(TeamChatText.quietNote).assertExists()
            onNodeWithTag(TeamChatTags.MUTED_ICON).assertDoesNotExist()
            onNodeWithTag(TeamChatTags.NOTICE).assertDoesNotExist()
            // 오류 띠가 아니라 자리다 — 사진 서명 요청도 없다(모양 틀림).
            assertEquals(0, r.h.requests.count { it.path.contains("team-chat-photos") })
            assertEquals(1, r.h.requests.count { it.rpcName == "team_chat_mark_read" })
        }
    }

    // 없으면: ⋯ 의 '이 방 알림 끄기'가 서버 값을 안 바꾸거나 · 끈 뒤 머리에 끔 표시가 서지 않는다.
    @Test
    fun muteFromMenuShowsMutedMark() = runTest {
        var muted = false
        val r = rig(override = { req, _ ->
            if (req.rpcName == "team_set_my_prefs") {
                muted = true
                """{"status":"ok","prefs":{"chat_muted":true}}"""
            } else {
                null
            }
        }, muted = { muted })
        advanceUntilIdle()
        runComposeUiTest {
            show { TeamChatRoomScreen(r.store, "team-1", onBack = {}) }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(TeamChatTags.MUTED_ICON).assertDoesNotExist()
            onNodeWithTag(TeamChatTags.MENU).performClick()
            waitForIdle()
            onNodeWithText(TeamChatText.muteAction).performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            assertTrue(r.h.requests.last { it.rpcName == "team_set_my_prefs" }.bodyText.contains("\"chat_muted\":true"))
            onNodeWithTag(TeamChatTags.MUTED_ICON).assertExists()
            onNodeWithText(TeamChatText.mutedNotice).assertExists()
        }
    }

    // 없으면: 메시지 탭 맨 위 절이 안 서거나 · 알림 끈 방이 파란 배지로 · 미리보기가 빈다.
    @Test
    fun listSectionShowsUnreadPreviewAndMutedGrayBadge() = runTest {
        val r = rig(muted = { true })
        advanceUntilIdle()
        var opened: String? = null
        runComposeUiTest {
            show { TeamChatListSection(r.store, onOpen = { opened = it }) }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(TeamChatTags.SECTION).assertExists()
            onNodeWithText(TeamChatText.sectionTitle).assertExists()
            onNodeWithText("가나: 사진", useUnmergedTree = true).assertExists() // 줄은 TalkBack 한 문장으로 합친다(clearAndSetSemantics)
            onNodeWithTag(TeamChatTags.badge("team-1"), useUnmergedTree = true).assertExists()
            assertEquals(0, r.store.badgeCount, "알림 끈 방은 탭 배지에서 뺀다")
            onNodeWithTag(TeamChatTags.row("team-1")).performClick()
            assertEquals("team-1", opened)
        }
    }

    // 없으면: 지금 탭 카드 · 그룹 화면의 [대화방] 단추가 문이 닫혀도 서거나, 남의 그룹 id 로 서거나, 누르면 그 방이 안 열린다.
    @Test
    fun entryButtonOpensOnlyMyRoom() = runTest {
        val r = rig()
        advanceUntilIdle()
        r.store.listDidAppear()
        advanceUntilIdle()
        var opened = 0
        runComposeUiTest {
            show {
                androidx.compose.foundation.layout.Column {
                    TeamChatEntryButton(r.store, "team-1") { opened += 1 }
                    TeamChatEntryButton(r.store, "team-9") { opened += 100 }
                }
            }
            waitForIdle()
            onNodeWithTag(TeamChatTags.entry("team-9")).assertDoesNotExist()
            onNodeWithTag(TeamChatTags.entry("team-1")).performClick()
            assertEquals(1, opened)
        }
    }

    // 없으면: legacy(켜는 날 전)에 절이 서거나 대화방 호출이 나간다.
    @Test
    fun legacyListSectionIsEmptyAndSilent() = runTest {
        val h = ScreenHarness(this, DemoFixtures(DemoFixtures.me), scenario = "me")
        val groups = GroupsStore(h.context, h.storeScope)
        val store = TeamChatStore(h.context, groups, h.storeScope)
        h.signIn()
        advanceUntilIdle()
        runComposeUiTest {
            show { TeamChatListSection(store, onOpen = {}) }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(TeamChatTags.SECTION).assertDoesNotExist()
        }
        assertEquals(0, h.requests.count { (it.rpcName ?: "").startsWith("team_chat_") })
    }

    // 없으면: 조립이 절 · 방 · 사진 고르기 · 배지 합 · 실시간 자리 · 로그아웃 사슬 중 하나를 빠뜨려도 컴파일은 초록이다(소스 계약 — 주석을 걷고 잰다).
    @Test
    fun assemblyIsWired() {
        val mp = File(requireNotNull(System.getProperty("aingcheck.mpRoot")))
        fun code(rel: String) = SwiftStyleComments.strip(File(mp, rel).readText()).filter { !it.isWhitespace() }
        val list = code("ui/src/commonMain/kotlin/com/yehsung/aingcheck/ui/screens/messages/MessagesListScreen.kt")
        assertTrue(list.contains("topSection?.let{section->item(\"team-chat\"){section()}}"), "메시지 탭 맨 위 절 한 줄")
        val entries = code("androidApp/src/main/kotlin/com/yehsung/aingcheck/android/screens/messages/MessagesEntries.kt")
        assertTrue(entries.contains("TeamChatListSection(chat,onOpen={teamId->open(Dest.TeamChat(teamId))})"))
        val nav = code("androidApp/src/main/kotlin/com/yehsung/aingcheck/android/nav/NavGraph.kt")
        assertTrue(nav.contains("MessagesListEntry(screens.messages,open,teamChat=groups.app?.phone?.teamChat)"))
        val room = code("androidApp/src/main/kotlin/com/yehsung/aingcheck/android/screens/groupchat/TeamChatEntries.kt")
        assertTrue(room.contains("ActivityResultContracts.PickVisualMedia()") && room.contains("store.preparePhoto(data?:ByteArray(0),teamId)"))
        val links = code("feature/phone/src/commonMain/kotlin/com/yehsung/aingcheck/feature/phone/app/PhoneContext.kt")
        assertTrue(links.contains("messages=(messages?.badgeCount?:0)+(teamChat?.badgeCount?:0)"), "메시지 탭 배지 = 1:1 + 대화방")
        val app = code("feature/phone/src/commonMain/kotlin/com/yehsung/aingcheck/feature/phone/app/PhoneAppModel.kt")
        assertTrue(app.contains("realtime.teamChat={teamChat.handleSignal()}"))
        assertTrue(app.contains("teamChat.reset()"), "로그아웃 사슬")
        assertTrue(app.contains("links.teamChat=teamChat"))
    }
}
