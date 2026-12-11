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
import androidx.compose.ui.test.assertCountEquals
import com.yehsung.aingcheck.core.stores.messages.MessageMuteText
import androidx.compose.ui.test.hasStateDescription
import androidx.compose.ui.test.assertContentDescriptionEquals
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.getBoundsInRoot
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.text.TeamChatText
import com.yehsung.aingcheck.core.session.app.ServerGate
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.screens.groups.TeamChatEntryButton
import com.yehsung.aingcheck.ui.screens.groups.TeamChatListSection
import com.yehsung.aingcheck.ui.screens.groups.TeamChatTags
import com.yehsung.aingcheck.ui.screens.messages.MessagesListScreen
import com.yehsung.aingcheck.ui.screens.messages.MessagesReachTags
import com.yehsung.aingcheck.ui.screens.messages.MessagesTags
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.RepoScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenScene
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenTestCollation
import com.yehsung.aingcheck.ui.theme.SwiftStyleComments
import java.io.File
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest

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

    private fun teamMine(chatMuted: Boolean, notifyMuted: Boolean = false) =
        """{"status":"ok","mode":"group","teams":[{"team_id":"team-1","name":"아잉 데모팀","role":"member","visibility":"public","join_policy":"open",""" +
            """"admin_managed":false,"member_count":3,"member_cap":50,"weekly_goal_hours":40,"joined_at":"2026-12-01T03:00:00+00:00",""" +
            """"prefs":{"show_work":true,"notify_muted":$notifyMuted,"chat_muted":$chatMuted,"celebrate":true},"invite":null,"pending_requests":0,"chat_unread":0}],"requests_out":[]}"""

    private val page =
        """{"status":"ok","items":[""" +
            """{"message_id":1,"from":null,"from_deleted":true,"body":"잘 지내요","photo":null,"created_at":"2026-12-01T00:00:01Z","hidden":false},""" +
            """{"message_id":2,"from":{"user_id":"$other","display_name":"가나","avatar_url":null,"character":"fox","status_message":null,"focus_mode":null,"center":null,"badge":null},"from_deleted":false,"body":"나쁜 말","photo":null,"created_at":"2026-12-01T00:00:02Z","hidden":true},""" +
            """{"message_id":3,"from":{"user_id":"$other","display_name":"가나","avatar_url":null,"character":"fox","status_message":null,"focus_mode":null,"center":null,"badge":null},"from_deleted":false,"body":null,"photo":{"path":"u1/f1.jpg","width":640,"height":480},"created_at":"2026-12-01T00:00:03Z","hidden":false},""" +
            """{"message_id":4,"from":{"user_id":"$me","display_name":"나","avatar_url":null,"character":"aing","status_message":null,"focus_mode":null,"center":null,"badge":null},"from_deleted":false,"body":"내 글이에요","photo":null,"created_at":"2026-12-01T00:00:04Z","hidden":false}""" +
            """],"next":null}"""

    private class Rig(val h: ScreenHarness, val groups: GroupsStore, val store: TeamChatStore)

    private val defaultUnread =
        """{"status":"ok","items":[{"team_id":"team-1","unread":4,"last":{"message_id":3,"from_display_name":"가나","preview":"사진"}}]}"""

    private fun TestScope.rig(
        override: (RecordedRequest, Boolean) -> String? = { _, _ -> null },
        muted: () -> Boolean = { false },
        groupMuted: Boolean = false,
        pageBody: String = page,
        unreadBody: String = defaultUnread,
    ): Rig {
        val h = ScreenHarness(this, DemoFixtures(DemoFixtures.me), scenario = "me")
        h.serverMode = TestServerMode.group
        h.prefs.putString(ServerGate.STORE_KEY, """{"user_id":"$me","bootstrap":${ServerModeFixtures.appBootstrapGroup}}""")
        h.override = { r ->
            when (r.rpcName) {
                ServerModeFixtures.TEAM_MINE -> teamMine(muted(), groupMuted)
                "team_chat_page" -> pageBody
                "team_chat_mark_read" -> """{"status":"ok"}"""
                "team_chat_unread" -> unreadBody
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
            // 〔판 14 · F16〕 탈퇴한 사람 글의 얼굴은 1:1 과 같은 '탈' 이니셜 부품 하나 — 가나(여우 캐릭터)의 얼굴은 아니다.
            onAllNodesWithTag(MessagesReachTags.DELETED_AVATAR, useUnmergedTree = true).assertCountEquals(1)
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

    private fun card(id: String, name: String, character: String) =
        """{"user_id":"$id","display_name":"$name","avatar_url":null,"character":"$character","status_message":null,"focus_mode":null,"center":null,"badge":null}"""

    private fun line(id: Long, from: String, body: String, at: String) =
        """{"message_id":$id,"from":$from,"from_deleted":false,"body":"$body","photo":null,"created_at":"2026-12-01T00:$at""" + """Z","hidden":false}"""

    /** 카톡 꼴 장면: 가나 둘(같은 분) · 다라 하나 · 나 둘(같은 분) · 다시 가나. */
    private val kakaoPage: String by lazy {
        val ga = card(other, "가나", "fox")
        val da = card("33333333-3333-4333-8333-333333333333", "다라", "aing")
        val mine = card(me, "나", "aing")
        """{"status":"ok","items":[""" + listOf(
            line(1, ga, "첫 말", "05:01"), line(2, ga, "둘째 말", "05:20"), line(3, da, "다른 사람", "05:30"),
            line(4, mine, "내 첫 말", "06:00"), line(5, mine, "내 둘째 말", "06:10"), line(6, ga, "다시 가나", "07:00"),
        ).joinToString(",") + """],"next":null}"""
    }

    // 〔다음 판 · 대표 12-01 "보내는 사람 프로필 사진도 좀 뜨게해줘 카톡방 참고해봐"〕 없으면: 이어 보낸 말마다 얼굴 · 별명이 서거나(지금 아이폰 꼴),
    // 이어진 말이 얼굴 자리만큼 들지 않아 줄이 어긋나거나, 같은 분 묶음의 말마다 시각이 찍히거나, 내 말에 얼굴이 선다.
    @Test
    fun kakaoRowsShowFaceOnceIndentContinuationAndTimeAtMinuteEnd() = runTest {
        val r = rig(pageBody = kakaoPage)
        advanceUntilIdle()
        runComposeUiTest {
            show { TeamChatRoomScreen(r.store, "team-1", onBack = {}) }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            fun has(tag: String) = onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()
            assertEquals(listOf(true, false, true, false, false, true), (1L..6L).map { has(TeamChatTags.avatar(it)) }, "얼굴은 남의 말 묶음 첫 말에만")
            assertEquals(listOf(true, false, true, false, false, true), (1L..6L).map { has(TeamChatTags.sender(it)) }, "별명도 얼굴과 같은 줄에만")
            assertEquals(listOf(false, true, true, false, true, true), (1L..6L).map { has(TeamChatTags.time(it)) }, "시각은 같은 분 묶음 끝에만")
            val first = onNodeWithText("첫 말", useUnmergedTree = true).getBoundsInRoot()
            val second = onNodeWithText("둘째 말", useUnmergedTree = true).getBoundsInRoot()
            assertEquals(first.left, second.left, "이어진 말은 얼굴 자리만큼 들여 첫 말과 줄을 맞춘다")
            val face = onNodeWithTag(TeamChatTags.avatar(1), useUnmergedTree = true).getBoundsInRoot()
            assertTrue(face.right < first.left, "얼굴은 말풍선 왼쪽")
            val name = onNodeWithTag(TeamChatTags.sender(1), useUnmergedTree = true).getBoundsInRoot()
            assertTrue(name.left >= face.right && name.bottom <= first.top, "별명은 얼굴 오른쪽 위 · 말풍선 위")
            val mineA = onNodeWithText("내 첫 말", useUnmergedTree = true).getBoundsInRoot()
            val mineB = onNodeWithText("내 둘째 말", useUnmergedTree = true).getBoundsInRoot()
            val mineTime = onNodeWithTag(TeamChatTags.time(5), useUnmergedTree = true).getBoundsInRoot()
            assertTrue(mineTime.right <= mineB.left && mineA.left > first.left, "내 말은 오른쪽 · 시각은 말풍선 왼쪽")
            val time2 = onNodeWithTag(TeamChatTags.time(2), useUnmergedTree = true).getBoundsInRoot()
            assertTrue(time2.left >= second.right, "남의 말 시각은 말풍선 오른쪽")
            assertEquals(2, onAllNodesWithText("09:05", useUnmergedTree = true).fetchSemanticsNodes().size, "가나 묶음 끝 · 다라(말한 사람이 바뀜)")
        }
    }

    /** 이모티콘 장면: 가나 기쁨 · 가나 없는 토큰(글자) — 같은 분 · 나 하트. */
    private val stickerPage: String by lazy {
        val ga = card(other, "가나", "fox")
        val mine = card(me, "나", "aing")
        """{"status":"ok","items":[""" + listOf(
            line(1, ga, "[아잉:기쁨]", "05:01"), line(2, ga, "[아잉:없는것]", "05:10"), line(3, mine, "[아잉:하트]", "06:00"),
        ).joinToString(",") + """],"next":null}"""
    }

    // 〔다음 판 · 아잉이 이모티콘 #d_BsLT4asPOLPq〕 없으면: 대화방에서 이모티콘이 '[아잉:기쁨]' 글자로 보이거나 · 없는 토큰까지 그림 자리가 되거나 ·
    // 이모티콘 말풍선이 묶음 · 시각 규칙에서 빠지거나 · 입력줄 단추 → 시트 → 칸이 토큰을 안 보내거나 쓰던 초안을 지운다.
    @Test
    fun stickerBubblesDrawArtAndSheetSendsTokenKeepingDraft() = runTest {
        val r = rig(pageBody = stickerPage, override = { req, _ -> if (req.rpcName == "team_chat_send") """{"status":"ok","message_id":9}""" else null })
        advanceUntilIdle()
        r.store.setDraft("쓰던 글", "team-1")
        runComposeUiTest {
            show { TeamChatRoomScreen(r.store, "team-1", onBack = {}) }
            testScheduler.advanceUntilIdle()
            fun has(tag: String) = onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()
            waitUntil(timeoutMillis = 10_000) { has(TeamChatTags.sticker(1)) && has(TeamChatTags.sticker(3)) }
            onNodeWithText("[아잉:기쁨]", useUnmergedTree = true).assertDoesNotExist()
            onNodeWithText("[아잉:하트]", useUnmergedTree = true).assertDoesNotExist()
            onNodeWithText("[아잉:없는것]", useUnmergedTree = true).assertExists() // 통째로 같은 토큰만 그림
            assertEquals(listOf(false, true, true), (1L..3L).map { has(TeamChatTags.time(it)) }, "이모티콘도 같은 분 묶음 끝에만 시각")
            assertEquals(listOf(true, false, false), (1L..3L).map { has(TeamChatTags.avatar(it)) })
            onNodeWithTag(TeamChatTags.STICKER_BUTTON).performClick()
            waitForIdle()
            onNodeWithTag(TeamChatTags.STICKER_SHEET).assertExists()
            onNodeWithTag(TeamChatTags.stickerCell("joy")).performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(TeamChatTags.STICKER_SHEET).assertDoesNotExist()
        }
        val sent = r.h.requests.filter { it.rpcName == "team_chat_send" }
        assertEquals(1, sent.size)
        assertTrue(sent.single().bodyText.contains("\"p_body\":\"[아잉:기쁨]\""), sent.single().bodyText)
        assertEquals("쓰던 글", r.store.draft("team-1"), "이모티콘은 입력칸 초안을 건드리지 않는다")
    }

    // 〔다음 판 · 대표 "단체방도 콕/메세지 창으로 위치하게"〕 없으면: 메시지 탭 대화방 줄에 마지막 글 시각이 없거나 · 이모티콘 미리보기가 날것 토큰이다.
    @Test
    fun listRowShowsLastTimeAndStickerPreview() = runTest {
        val r = rig(
            unreadBody = """{"status":"ok","items":[{"team_id":"team-1","unread":2,"last":{"message_id":9,"from_display_name":"가나","preview":"[아잉:하트]","created_at":"2026-09-17T04:58:00Z"}}]}""",
        )
        advanceUntilIdle()
        runComposeUiTest {
            show { TeamChatListSection(r.store, onOpen = {}) }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithText("가나: 아잉이 하트", useUnmergedTree = true).assertExists()
            onNodeWithTag(TeamChatTags.roomTime("team-1"), useUnmergedTree = true).assertExists()
            onNodeWithText("13:58", useUnmergedTree = true).assertExists() // 데모 시계 2026-09-17 14:05 KST — 오늘이면 시:분
        }
    }

    // 〔다음 판 · 아이폰 HANDOFF-group-chat-placement-1201〕 없으면: 대화방 묶음이 서도 [모두 읽음]이 1:1 목록 아래에 남아 대화방을 못 읽음으로 두거나 ·
    // '1:1 대화' 머리가 없거나 · 줄에 인원 · '나: …' · 묶음 머리 'N개'가 아이폰과 다르다.
    @Test
    fun messagesListPutsMarkAllOnTopAndReadsRoomsToo() = runTest {
        val r = rig(
            unreadBody = """{"status":"ok","items":[{"team_id":"team-1","unread":2,"last":{"message_id":9,"from_display_name":"나","preview":"안녕","created_at":"2026-09-17T04:58:00Z","mine":true}}]}""",
        )
        val messages = MessagesStore(r.h.context, r.h.storeScope, ScreenTestCollation, newLocalID = { "local-1" }, focusSendGate = true)
        advanceUntilIdle()
        runComposeUiTest {
            show {
                MessagesListScreen(
                    messages, onOpen = {}, onNewConversation = {}, onMegaphone = {},
                    topSection = { TeamChatListSection(r.store, onOpen = {}) }, groupChat = r.store,
                )
            }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithText("나: 안녕", useUnmergedTree = true).assertExists()
            onNodeWithText("3명", useUnmergedTree = true).assertExists() // team_mine member_count
            onNodeWithText("1개", useUnmergedTree = true).assertExists()
            onNodeWithTag(MessagesTags.DIRECT_HEADER).assertExists()
            val mark = onNodeWithTag(MessagesTags.MARK_ALL_READ).getBoundsInRoot()
            val section = onNodeWithTag(TeamChatTags.SECTION).getBoundsInRoot()
            val direct = onNodeWithTag(MessagesTags.DIRECT_HEADER).getBoundsInRoot()
            assertTrue(mark.bottom <= section.top && section.bottom <= direct.top, "[모두 읽음] → 대화방 묶음 → '1:1 대화'")
            onNodeWithTag(MessagesTags.MARK_ALL_READ).performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
        }
        assertTrue(r.h.requests.any { it.rpcName == "team_chat_mark_read" && it.bodyText.contains("\"p_up_to\":9") }, "대화방도 마지막 글까지 읽음")
        assertEquals(0L, r.store.rooms.single().unread)
    }

    // 〔B11c〕 없으면: 머리 종이 서버 값을 안 바꾸거나 · 끈 뒤 종이 빗금 종(읽는 말 '켜기' · 상태 '꺼짐')으로 안 바뀌거나 · ⋯ 메뉴가 남는다.
    @Test
    fun muteFromHeaderBellShowsMutedBell() = runTest {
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
            onAllNodesWithTag(TeamChatTags.MENU).assertCountEquals(0)
            onNodeWithTag(TeamChatTags.MUTE_BELL).assertContentDescriptionEquals(TeamChatText.muteAction)
            onNodeWithTag(TeamChatTags.MUTE_BELL).assert(hasStateDescription(MessageMuteText.unmutedState))
            onNodeWithTag(TeamChatTags.MUTE_BELL).performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            assertTrue(r.h.requests.last { it.rpcName == "team_set_my_prefs" }.bodyText.contains("\"chat_muted\":true"))
            onNodeWithTag(TeamChatTags.MUTE_BELL).assertContentDescriptionEquals(TeamChatText.unmuteAction)
            onNodeWithTag(TeamChatTags.MUTE_BELL).assert(hasStateDescription(MessageMuteText.mutedState))
            // 방을 끈 것은 종이 보인다 — 따로 '알림 끔' 표시를 겹쳐 세우지 않는다.
            onNodeWithTag(TeamChatTags.MUTED_ICON).assertDoesNotExist()
            onNodeWithText(TeamChatText.mutedNotice).assertExists()
        }
    }

    // 〔B11c〕 없으면: 그룹 알림을 꺼서 이 방도 조용한데 머리에 아무 표시가 없다(종은 방 설정만 보이므로 켜진 종 옆에 작은 '알림 끔').
    @Test
    fun groupMutedRoomShowsMarkBesideAnOnBell() = runTest {
        val r = rig(groupMuted = true)
        advanceUntilIdle()
        runComposeUiTest {
            show { TeamChatRoomScreen(r.store, "team-1", onBack = {}) }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(TeamChatTags.MUTED_ICON).assertExists()
            onNodeWithTag(TeamChatTags.MUTE_BELL).assertContentDescriptionEquals(TeamChatText.muteAction)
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
        assertTrue(nav.contains("MessagesListEntry(screens.messages,open,teamChat=groups.app?.phone?.teamChat"), "메시지 탭에 대화방 스토어(판 13 B04 부터 그룹 스토어도 함께 — 당겨서 새로고침)")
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
