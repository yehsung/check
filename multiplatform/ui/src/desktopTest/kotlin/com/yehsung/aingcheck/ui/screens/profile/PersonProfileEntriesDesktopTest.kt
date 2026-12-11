// 〔다음 판 · 프로필 12-05〕 프로필 시트 입구 · 시트 의미(데스크톱 오프스크린 — 인계 .claude/profile-1205/handoff-android.md §7 'ui desktopTest').
//  ① 그룹원 화면: 줄(내 줄 포함) 누르기 = 프로필, 관리 메뉴는 끝의 진짜 ⋯ 단추. [메시지 보내기] → 그 사람 대화 · [내 프로필 고치기] → 나 탭 프로필.
//  ② 재료가 없으면(Windows · profile == null) 줄 누르기는 지금처럼 관리 메뉴 — 프로필 시트는 서지 않는다.
//  ③ 그룹 문이 닫히면(되돌리는 날) 재료를 넘겨도 줄이 프로필을 열지 않는다. 기준선 = 문만 열린 같은 장면.
//  ④ 시트 ⋯ 항목 · 차단 확인 시트 · 신고 시트로 가는 걸음 · 순위 칸(team_person_ranking 한 번).
// GroupManageDesktopTest 는 고치지 않는다(재료 없이 부르는 길 그대로).
package com.yehsung.aingcheck.ui.screens.profile

import com.yehsung.aingcheck.ui.components.kit.ConfirmSheetTags
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.semantics.SemanticsActions
import com.yehsung.aingcheck.core.rules.text.BlockReportText
import com.yehsung.aingcheck.core.wire.models.AppBootstrap
import com.yehsung.aingcheck.core.stores.groups.GroupManageText
import com.yehsung.aingcheck.core.stores.groups.GroupMembersStore
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.core.stores.profile.PersonProfileMenuItem
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.screens.groups.GroupManageTags
import com.yehsung.aingcheck.ui.screens.groups.GroupMembersScreen
import com.yehsung.aingcheck.ui.screens.groups.GroupReportTags
import com.yehsung.aingcheck.ui.screens.groups.TeamChatTags
import com.yehsung.aingcheck.ui.screens.messages.MessagesTags
import com.yehsung.aingcheck.ui.screens.session.kit.KitTags
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenArt
import com.yehsung.aingcheck.ui.screens.session.kit.ScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenTestCollation
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
class PersonProfileEntriesDesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private val me = DemoFixtures.DEMO_USER

    private val teamMine = """{"status":"ok","mode":"group","requests_out":[],"teams":[
        {"team_id":"g-1","name":"새벽반","role":"owner","visibility":"public","join_policy":"open","member_count":3,"member_cap":50,"weekly_goal_hours":40,
         "joined_at":"2026-12-01T03:00:00+00:00","prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},
         "invite":null,"pending_requests":0,"chat_unread":0,"invite_by_members":false}]}"""

    private fun boardRow(id: String, name: String, role: String): String =
        """{"user_id":"$id","display_name":"$name","avatar_url":null,"character":"fox","status_message":"발표 준비 중","role":"$role","center":null,""" +
            """"focus_mode":false,"badge":null,"work":{"visible":true,"is_working":true,"working_since":"2026-12-01T01:00:00Z","today_seconds":3600,"week_seconds":7200,"stale":false}}"""

    private fun person(id: String, rank: Int) =
        """{"person":{"user_id":"$id","display_name":"$id","avatar_url":null,"character":"aing","status_message":null,"focus_mode":null,"center":null,"badge":null},"week_seconds":0,"rank":$rank}"""

    private fun routes(req: RecordedRequest): String? = when (req.rpcName) {
        "team_mine" -> teamMine
        "team_status_board" -> """{"status":"ok","team":{"team_id":"g-1","name":"새벽반","member_count":3,"my_role":"owner"},"members":[""" +
            boardRow(me, "나", "owner") + "," + boardRow("u-2", "민트", "member") + "," + boardRow("u-3", "달토끼", "deputy") + "]}"
        "team_person_ranking" -> """{"status":"ok","week_start":"2026-11-30","rows":[${person("u-3", 1)},${person("u-2", 2)},${person(me, 3)}]}"""
        "list_blocks" -> "[]"
        "app_user_directory" -> "[]"
        else -> null
    }

    private class Rig(val h: ScreenHarness, val groups: GroupsStore, val messages: MessagesStore) {
        val opened = mutableListOf<String>()
        var myProfile = 0
        val deps = PersonProfileDeps(messages, groups, openConversation = { opened += it }, openMyProfile = { myProfile += 1 })
    }

    private fun TestScope.rig(): Rig {
        val h = ScreenHarness(this, DemoFixtures(emptyList()))
        h.serverMode = TestServerMode.group
        h.override = ::routes
        h.signIn(me)
        val groups = GroupsStore(h.context, h.storeScope)
        advanceUntilIdle()
        groups.refresh()
        advanceUntilIdle()
        check(groups.isOpen && groups.groups.size == 1) { "시험 조립: group 문 · 그룹 하나" }
        val messages = MessagesStore(h.context, h.storeScope, ScreenTestCollation, newLocalID = { "local-1" })
        return Rig(h, groups, messages)
    }

    private val kitArt: ScreenArt by lazy { ScreenArt.bundledOnly() }

    private fun frame(content: @Composable () -> Unit): @Composable () -> Unit =
        W4cDesktopSnapshots.frame(false, W, H) { CompositionLocalProvider(LocalScreenArt provides kitArt) { content() } }

    private val clickable = SemanticsMatcher.keyIsDefined(SemanticsActions.OnClick)

    /** 시트의 LaunchedEffect(compose 쪽)와 가짜 서버(runTest 쪽)가 번갈아 돈다 — 몇 번 주고받아 가라앉힌다. */
    private fun androidx.compose.ui.test.ComposeUiTest.settle(scope: TestScope) {
        repeat(4) {
            scope.testScheduler.advanceUntilIdle()
            waitForIdle()
        }
    }

    // ---------------------------------------------------------------- ⓪ 그룹 화면 '이번 주 순위'(B7)

    // 없으면: 순위 줄을 눌러도 아무것도 안 뜬다 — 그룹원 화면과 같은 프로필 시트가 떠야 한다.
    @Test
    fun groupHomeRankRowOpensTheSameProfile() = runTest {
        val r = rig()
        val store = com.yehsung.aingcheck.core.stores.groups.GroupSettingsStore(r.groups, "g-1")
        val board = GroupMembersStore(r.groups, "g-1")
        runComposeUiTest {
            setContent {
                frame {
                    com.yehsung.aingcheck.ui.screens.groups.GroupInfoScreen(
                        store, com.yehsung.aingcheck.ui.screens.groups.GroupInfoActions({}, {}, {}, {}, {}), scrollable = false, board = board, profile = r.deps,
                    )
                }()
            }
            settle(this@runTest)
            onNodeWithTag(GroupManageTags.rankRow("u-2")).assert(clickable).performClick()
            settle(this@runTest)
            onNodeWithTag(PersonProfileTags.SHEET).assertExists()
            onNodeWithTag(PersonProfileTags.NAME).assertTextContains("민트")
        }
        assertTrue(r.h.requests.none { it.rpcName == "report_target" || it.rpcName == "block_user" })
    }

    // ---------------------------------------------------------------- ① 그룹원 화면

    // 없으면: 대표가 말한 '그룹 목록에서 사람을 눌러도 아무것도 안 뜬다'가 그대로이거나, 관리 메뉴로 가는 길이 사라진다.
    @Test
    fun membersRowOpensProfileAndDotsOpenTheManageMenu() = runTest {
        val r = rig()
        val members = GroupMembersStore(r.groups, "g-1")
        runComposeUiTest {
            setContent { frame { GroupMembersScreen(members, onBack = {}, scrollable = false, profile = r.deps) }() }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(GroupManageTags.memberRow("u-2")).performClick()
            settle(this@runTest)
            onNodeWithTag(PersonProfileTags.SHEET).assertExists()
            onNodeWithTag(PersonProfileTags.NAME).assertTextContains("민트")
            onNodeWithTag(PersonProfileTags.STATUS).assertExists()
            onNodeWithTag(PersonProfileTags.WORK).assertExists()
            onNodeWithTag(PersonProfileTags.TILE_TODAY).assertExists()
            onNodeWithTag(PersonProfileTags.TILE_RANK).assert(SemanticsMatcher.expectValue(androidx.compose.ui.semantics.SemanticsProperties.ContentDescription, listOf("새벽반 이번 주 순위 2위, 3명 중")))
            onNodeWithTag(PersonProfileTags.group("g-1"), useUnmergedTree = true).assertExists()
            onNodeWithTag(PersonProfileTags.MESSAGE).assertIsEnabled().assertTextContains("메시지 보내기")
            // ⋯ 항목: 신고 · 차단 · 신고하고 차단.
            onNodeWithTag(PersonProfileTags.MENU).performClick()
            waitForIdle()
            for (item in listOf(PersonProfileMenuItem.Report, PersonProfileMenuItem.Block, PersonProfileMenuItem.ReportAndBlock)) {
                onNodeWithTag(PersonProfileTags.menuItem(item)).assertExists()
            }
            onAllNodesWithTag(PersonProfileTags.menuItem(PersonProfileMenuItem.Unblock)).assertCountEquals(0)
            // [차단] → 1:1 과 같은 차단 확인 시트(확인 없는 차단 없음) → 닫으면 프로필로.
            onNodeWithTag(PersonProfileTags.menuItem(PersonProfileMenuItem.Block)).performClick()
            waitForIdle()
            onNodeWithTag(MessagesTags.BLOCK_SHEET).assertExists()
            onNodeWithText(BlockReportText.blockConfirmTitle("민트")).assertExists()
            onNodeWithTag(KitTags.SHEET_CLOSE).performClick()
            waitForIdle()
            onNodeWithTag(PersonProfileTags.SHEET).assertExists()
            // [신고하고 차단] → '{이름}님을 신고할까요?' + [신고하고 차단].
            onNodeWithTag(PersonProfileTags.MENU).performClick()
            waitForIdle()
            onNodeWithTag(PersonProfileTags.menuItem(PersonProfileMenuItem.ReportAndBlock)).performClick()
            waitForIdle()
            onNodeWithText("민트님을 신고할까요?").assertExists()
            onNodeWithTag(GroupReportTags.SUBMIT).assertTextContains("신고하고 차단")
            onNodeWithTag(KitTags.SHEET_CLOSE).performClick()
            waitForIdle()
            // [메시지 보내기] → 시트가 닫히고 그 사람 대화.
            onNodeWithTag(PersonProfileTags.MESSAGE).performClick()
            waitForIdle()
            onAllNodesWithTag(PersonProfileTags.SHEET).assertCountEquals(0)
            // 관리 메뉴는 ⋯ 단추로.
            onNodeWithTag(GroupManageTags.memberMenu("u-2")).assert(clickable).performClick()
            waitForIdle()
            onNodeWithText(GroupManageText.memberActionsTitle("민트")).assertExists()
        }
        assertEquals(listOf("u-2"), r.opened)
        assertTrue(r.h.requests.none { it.rpcName == "report_target" || it.rpcName == "block_user" }, "열고 닫기만 했는데 보냈다")
        assertEquals(1, r.h.requests.count { it.rpcName == "team_person_ranking" }, "순위는 시트가 한 번 읽는다")
    }

    // 없으면: 내 줄이 신고 · 차단 메뉴를 띄우거나 [내 프로필 고치기]가 나 탭으로 가지 않는다.
    @Test
    fun myRowOpensMyProfileWithEditButton() = runTest {
        val r = rig()
        val members = GroupMembersStore(r.groups, "g-1")
        runComposeUiTest {
            setContent { frame { GroupMembersScreen(members, onBack = {}, scrollable = false, profile = r.deps) }() }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(GroupManageTags.memberRow(me)).performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(PersonProfileTags.SHEET).assertExists()
            onAllNodesWithTag(PersonProfileTags.MENU).assertCountEquals(0)
            onAllNodesWithTag(PersonProfileTags.MESSAGE).assertCountEquals(0)
            onAllNodesWithTag(PersonProfileTags.GROUPS).assertCountEquals(0)
            onNodeWithTag(PersonProfileTags.EDIT).assertTextContains("내 프로필 고치기").performClick()
            waitForIdle()
            onAllNodesWithTag(PersonProfileTags.SHEET).assertCountEquals(0)
        }
        assertEquals(1, r.myProfile)
        assertEquals(emptyList(), r.opened)
    }

    // ---------------------------------------------------------------- ② 재료 없음(Windows)

    @Test
    fun withoutProfileDepsRowStillOpensTheManageMenu() = runTest {
        val r = rig()
        val members = GroupMembersStore(r.groups, "g-1")
        runComposeUiTest {
            setContent { frame { GroupMembersScreen(members, onBack = {}, scrollable = false) }() }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(GroupManageTags.memberMenu("u-2"), useUnmergedTree = true).assert(SemanticsMatcher.keyNotDefined(SemanticsActions.OnClick))
            onNodeWithTag(GroupManageTags.memberRow("u-2")).performClick()
            waitForIdle()
            onAllNodesWithTag(PersonProfileTags.SHEET).assertCountEquals(0)
            onNodeWithText(GroupManageText.memberActionsTitle("민트")).assertExists()
        }
    }

    // ---------------------------------------------------------------- ③ 그룹 문 닫힘

    // 없으면: 되돌리는 날(그룹 화면 문이 닫힌 날)에도 사람을 누르면 그룹 맥락 프로필이 열린다.
    @Test
    fun closedGateMeansNoProfileTapEvenWithDeps() = runTest {
        for (open in listOf(true, false)) {
            val r = rig()
            val members = GroupMembersStore(r.groups, "g-1")
            members.load()
            advanceUntilIdle()
            if (!open) r.h.session.serverGate.applyBootstrap(me, SwiftJson.decode(AppBootstrap.serializer(), """{"mode":"legacy"}"""))
            runComposeUiTest {
                setContent { frame { GroupMembersScreen(members, onBack = {}, scrollable = false, profile = r.deps) }() }
                testScheduler.advanceUntilIdle()
                waitForIdle()
                // 줄 태그는 GroupRow 바깥 칸이고 누름은 안쪽 줄에 있다 — 누른 결과(시트가 서나)로 잰다.
                val row = onNodeWithTag(GroupManageTags.memberRow("u-2"))
                if (open) {
                    row.performClick()
                    waitForIdle()
                    onNodeWithTag(PersonProfileTags.SHEET).assertExists()
                } else {
                    row.performClick()
                    waitForIdle()
                    onAllNodesWithTag(PersonProfileTags.SHEET).assertCountEquals(0)
                }
            }
        }
    }

    // ---------------------------------------------------------------- ⑤ 대화방 얼굴 · 별명 · 1:1 머리

    private val chatPage =
        """{"status":"ok","items":[""" +
            """{"message_id":1,"from":null,"from_deleted":true,"body":"탈퇴한 사람 말","photo":null,"created_at":"2026-12-01T00:00:01Z","hidden":false},""" +
            """{"message_id":2,"from":{"user_id":"u-2","display_name":"민트","avatar_url":null,"character":"fox","status_message":null,"focus_mode":null,"center":null,"badge":null},"from_deleted":false,"body":"안녕하세요","photo":null,"created_at":"2026-12-01T00:00:02Z","hidden":false}""" +
            """],"next":null}"""

    private fun chatRoutes(req: RecordedRequest): String? = when (req.rpcName) {
        "team_chat_page" -> chatPage
        "team_chat_mark_read" -> """{"status":"ok"}"""
        "team_chat_unread" -> """{"status":"ok","items":[]}"""
        else -> routes(req)
    }

    private fun onClickOf(nodes: List<androidx.compose.ui.semantics.SemanticsNode>): Boolean = nodes.any { SemanticsActions.OnClick in it.config }

    // 없으면: 대화방에서 보낸 사람 얼굴 · 별명을 눌러도 아무것도 안 뜨거나, 탈퇴한 사람(id 없음) 얼굴이 빈 프로필을 연다. 기준선 = 재료 없는 같은 방.
    @Test
    fun roomFaceAndNameOpenProfileButNotForDeletedSenders() = runTest {
        for (withProfile in listOf(true, false)) {
            val r = rig()
            r.h.override = ::chatRoutes
            val room = com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore(r.h.context, r.groups, r.h.storeScope)
            advanceUntilIdle()
            check(room.gateOpen) { "시험 조립: 대화방 문" }
            runComposeUiTest {
                setContent {
                    frame {
                        com.yehsung.aingcheck.ui.screens.groupchat.TeamChatRoomScreen(room, "g-1", onBack = {}, profile = if (withProfile) r.deps else null)
                    }()
                }
                settle(this@runTest)
                val face = onAllNodesWithTag(TeamChatTags.avatar(2), useUnmergedTree = true).fetchSemanticsNodes()
                val name = onAllNodesWithTag(TeamChatTags.sender(2), useUnmergedTree = true).fetchSemanticsNodes()
                assertTrue(face.isNotEmpty() && name.isNotEmpty(), "시험 조립: 민트 말에 얼굴 · 별명이 선다")
                assertEquals(withProfile, onClickOf(face), "얼굴 누름(재료 $withProfile)")
                assertEquals(withProfile, onClickOf(name), "별명 누름(재료 $withProfile)")
                val gone = onAllNodesWithTag(TeamChatTags.avatar(1), useUnmergedTree = true).fetchSemanticsNodes()
                assertEquals(false, onClickOf(gone), "탈퇴한 사람 얼굴은 누를 수 없다")
                if (withProfile) {
                    onNodeWithTag(TeamChatTags.avatar(2), useUnmergedTree = true).performClick()
                    settle(this@runTest)
                    onNodeWithTag(PersonProfileTags.SHEET).assertExists()
                    onNodeWithTag(PersonProfileTags.NAME).assertTextContains("민트")
                    onNodeWithTag(PersonProfileTags.MESSAGE).performClick()
                    waitForIdle()
                    onAllNodesWithTag(PersonProfileTags.SHEET).assertCountEquals(0)
                }
            }
            assertEquals(if (withProfile) listOf("u-2") else emptyList(), r.opened, "대화방 [메시지 보내기] → 그 사람 1:1")
        }
    }

    // 〔검토 C-5〕 재료는 그대로 두고 서버 문만 닫는다(되돌리는 날) — 대화방 얼굴 · 별명의 누름이 문을 따라 사라져야 한다. 기준선 = 같은 방의 열린 문.
    @Test
    fun roomFaceAndNameFollowTheServerGate() = runTest {
        val r = rig()
        r.h.override = ::chatRoutes
        val room = com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore(r.h.context, r.groups, r.h.storeScope)
        advanceUntilIdle()
        check(room.gateOpen) { "시험 조립: 대화방 문" }
        runComposeUiTest {
            setContent { frame { com.yehsung.aingcheck.ui.screens.groupchat.TeamChatRoomScreen(room, "g-1", onBack = {}, profile = r.deps) }() }
            settle(this@runTest)
            assertTrue(onClickOf(onAllNodesWithTag(TeamChatTags.avatar(2), useUnmergedTree = true).fetchSemanticsNodes()), "열린 문: 얼굴 누름")
            assertTrue(onClickOf(onAllNodesWithTag(TeamChatTags.sender(2), useUnmergedTree = true).fetchSemanticsNodes()), "열린 문: 별명 누름")
            r.h.session.serverGate.applyBootstrap(me, SwiftJson.decode(AppBootstrap.serializer(), """{"mode":"legacy"}"""))
            settle(this@runTest)
            assertEquals(false, onClickOf(onAllNodesWithTag(TeamChatTags.avatar(2), useUnmergedTree = true).fetchSemanticsNodes()), "닫힌 문: 얼굴 누름이 남았다")
            assertEquals(false, onClickOf(onAllNodesWithTag(TeamChatTags.sender(2), useUnmergedTree = true).fetchSemanticsNodes()), "닫힌 문: 별명 누름이 남았다")
        }
    }

    private val dmHistory =
        """[{"id":"m-1","from_user":"u-2","to_user":"$me","body":"회의 자료 보셨어요?","created_at":null,"is_mine":false,""" +
            """"peer_user_id":"u-2","peer_display_name":"민트","peer_avatar_url":null,"created_epoch":1789617900,"read_by_peer":null,"unread":false,"kind":"message"}]"""

    private fun dmRoutes(req: RecordedRequest): String? = when (req.rpcName) {
        "message_history_with_pokes" -> dmHistory
        "message_unread_summary" -> """{"status":"ok","total":0,"peers":[]}"""
        "mark_conversation_read" -> """{"status":"ok","advanced":true,"unread":0,"poke_advanced":true,"poke_unread":0}"""
        "message_page" -> "[]"
        else -> routes(req)
    }

    // 없으면: 1:1 머리의 얼굴 · 이름표를 눌러도 아무것도 안 뜨거나, 되돌리는 날(그룹 문 닫힘) · 재료 없는 판(Windows)에도 누름이 남는다.
    @Test
    fun conversationHeaderOpensProfileOnlyWithDepsAndOpenGate() = runTest {
        for ((withProfile, open) in listOf(true to true, false to true, true to false)) {
            val r = rig()
            r.h.override = ::dmRoutes
            r.messages.appDidBecomeActive()
            advanceUntilIdle()
            if (!open) r.h.session.serverGate.applyBootstrap(me, SwiftJson.decode(AppBootstrap.serializer(), """{"mode":"legacy"}"""))
            val left = mutableListOf<Unit>()
            runComposeUiTest {
                setContent {
                    frame {
                        com.yehsung.aingcheck.ui.screens.messages.ConversationScreen(
                            r.messages, "u-2", onBack = {}, composerState = androidx.compose.foundation.text.input.rememberTextFieldState(),
                            onLeave = { left += Unit }, profile = if (withProfile) r.deps else null,
                        )
                    }()
                }
                settle(this@runTest)
                val face = onAllNodesWithTag(MessagesTags.HEADER_AVATAR, useUnmergedTree = true).fetchSemanticsNodes()
                val plate = onAllNodesWithTag(MessagesTags.NAMEPLATE, useUnmergedTree = true).fetchSemanticsNodes()
                assertTrue(face.isNotEmpty() && plate.isNotEmpty(), "시험 조립: 머리 얼굴 · 이름표가 선다")
                val clicks = withProfile && open
                assertEquals(clicks, onClickOf(face), "머리 얼굴(재료 $withProfile · 문 $open)")
                assertEquals(clicks, onClickOf(plate), "이름표(재료 $withProfile · 문 $open)")
                if (clicks) {
                    onNodeWithTag(MessagesTags.NAMEPLATE, useUnmergedTree = true).performClick()
                    settle(this@runTest)
                    onNodeWithTag(PersonProfileTags.SHEET).assertExists()
                    // 1:1 머리에서 [메시지 보내기]는 시트만 닫는다(이미 그 대화) — 새 대화를 열지 않는다.
                    onNodeWithTag(PersonProfileTags.MESSAGE).performClick()
                    waitForIdle()
                    onAllNodesWithTag(PersonProfileTags.SHEET).assertCountEquals(0)
                }
            }
            assertEquals(emptyList(), r.opened, "1:1 머리에서는 대화를 새로 열지 않는다")
            assertEquals(emptyList(), left)
        }
    }

    // ---------------------------------------------------------------- 〔검토 A-1〕 오래 켜 둔 그룹원 화면

    private fun restingRow(id: String, name: String, role: String): String =
        """{"user_id":"$id","display_name":"$name","avatar_url":null,"character":"fox","status_message":"발표 준비 중","role":"$role","center":null,""" +
            """"focus_mode":false,"badge":null,"work":{"visible":true,"is_working":false,"working_since":null,"today_seconds":3600,"week_seconds":7200,"stale":false}}"""

    // 없으면: 그룹원 화면을 30분 켜 둔 뒤 누르면, 그 사이 근무를 끝낸 사람이 '근무 중'으로 뜨고 오늘 값이 30분 부풀어 보인다(받은 명단을 그대로 늘린다).
    // ① 다시 받기 성공 → 서버가 지금 준 '쉬는 중' ② 다시 받기 실패 → 끊김을 지금 시각으로 재 '연결 끊김' · 오늘은 서버 값에서 멈춤. 기준선 = 갓 받은 명단(다시 받지 않음).
    @Test
    fun staleMembersBoardIsRefetchedWhenTheProfileOpens() = runTest {
        for (case in listOf("fresh", "ok", "fail")) {
            val r = rig()
            var ended = false
            r.h.override = { req ->
                if (req.rpcName == "team_status_board" && ended) {
                    """{"status":"ok","team":{"team_id":"g-1","name":"새벽반","member_count":3,"my_role":"owner"},"members":[""" +
                        boardRow(me, "나", "owner") + "," + restingRow("u-2", "민트", "member") + "," + boardRow("u-3", "달토끼", "deputy") + "]}"
                } else routes(req)
            }
            if (case == "fail") r.h.overrideStatus = { req -> if (req.rpcName == "team_status_board" && ended) 500 else null }
            val members = GroupMembersStore(r.groups, "g-1")
            runComposeUiTest {
                setContent { frame { GroupMembersScreen(members, onBack = {}, scrollable = false, profile = r.deps) }() }
                settle(this@runTest)
                assertEquals(1, r.h.requests.count { it.rpcName == "team_status_board" }, "시험 조립: 화면이 들어올 때 한 번 받는다")
                if (case != "fresh") {
                    // 30분 동안 켜 둔다. 그 사이 민트가 근무를 끝냈다(서버 사실).
                    this@runTest.testScheduler.advanceTimeBy(30 * 60_000L)
                    ended = true
                }
                onNodeWithTag(GroupManageTags.memberRow("u-2")).performClick()
                settle(this@runTest)
                onNodeWithTag(PersonProfileTags.SHEET).assertExists()
                val work = onNodeWithTag(PersonProfileTags.WORK)
                val today = onNodeWithTag(PersonProfileTags.TILE_TODAY)
                val spoken = androidx.compose.ui.semantics.SemanticsProperties.ContentDescription
                when (case) {
                    "fresh" -> {
                        assertEquals(1, r.h.requests.count { it.rpcName == "team_status_board" }, "갓 받은 명단은 다시 받지 않는다")
                        work.assertTextContains("근무 중", substring = true)
                    }
                    "ok" -> {
                        assertEquals(2, r.h.requests.count { it.rpcName == "team_status_board" }, "오래된 명단은 시트가 열릴 때 다시 받는다")
                        work.assertTextContains("쉬는 중")
                        today.assert(SemanticsMatcher.expectValue(spoken, listOf("오늘 근무 1시간 0분")))
                    }
                    "fail" -> {
                        assertEquals(2, r.h.requests.count { it.rpcName == "team_status_board" }, "오래된 명단은 시트가 열릴 때 다시 받는다")
                        work.assertTextContains("연결 끊김")
                        // 끊기면 서버 값에서 멈춘다(30분을 더하지 않는다).
                        today.assert(SemanticsMatcher.expectValue(spoken, listOf("오늘 근무 1시간 0분")))
                    }
                }
            }
        }
    }

    // ---------------------------------------------------------------- 〔검토 C-2 · B-1 · B-6〕 1:1 머리의 보통 · 같은 그룹 아님 · 받기 실패

    private fun directoryRow(id: String, name: String, teams: List<String>): String =
        """{"user_id":"$id","display_name":"$name","avatar_url":null,"is_working":true,"message_capable":true,"center":null,"status_message":null,""" +
            """"focus_mode":false,"team_ids":[${teams.joinToString(",") { "\"$it\"" }}]}"""

    // 없으면: 1:1 머리에서 연 같은 그룹 사람이 '같은 그룹 아님'(이름만)으로 그려지거나, 모르는 사람의 무대에 아잉을 지어 그린다.
    @Test
    fun conversationHeaderSameGroupShowsBoardAndOutsideShowsNameOnly() = runTest {
        for (same in listOf(true, false)) {
            val r = rig()
            r.h.override = { req ->
                if (req.rpcName == "app_user_directory") "[" + directoryRow("u-2", "민트", if (same) listOf("g-1") else emptyList()) + "]" else dmRoutes(req)
            }
            r.messages.appDidBecomeActive()
            advanceUntilIdle()
            runComposeUiTest {
                setContent {
                    frame {
                        com.yehsung.aingcheck.ui.screens.messages.ConversationScreen(
                            r.messages, "u-2", onBack = {}, composerState = androidx.compose.foundation.text.input.rememberTextFieldState(),
                            onLeave = {}, profile = r.deps,
                        )
                    }()
                }
                settle(this@runTest)
                onNodeWithTag(MessagesTags.NAMEPLATE, useUnmergedTree = true).performClick()
                settle(this@runTest)
                onNodeWithTag(PersonProfileTags.SHEET).assertExists()
                if (same) {
                    onNodeWithTag(PersonProfileTags.TILES).assertExists()
                    onNodeWithTag(PersonProfileTags.WORK).assertExists()
                    onNodeWithTag(PersonProfileTags.STAGE).assertExists()
                    onNodeWithTag(PersonProfileTags.group("g-1"), useUnmergedTree = true).assertExists()
                    onNodeWithTag(PersonProfileTags.MENU).performClick()
                    waitForIdle()
                    onNodeWithTag(PersonProfileTags.menuItem(PersonProfileMenuItem.Report)).assertExists()
                } else {
                    onAllNodesWithTag(PersonProfileTags.TILES).assertCountEquals(0)
                    onAllNodesWithTag(PersonProfileTags.WORK).assertCountEquals(0)
                    // 캐릭터를 모르는 사람(1:1 머리 · 같은 그룹 아님)은 무대를 접는다 — 44dp 얼굴(이니셜)과 같은 판정.
                    onAllNodesWithTag(PersonProfileTags.STAGE).assertCountEquals(0)
                    onNodeWithTag(PersonProfileTags.MENU).performClick()
                    waitForIdle()
                    onAllNodesWithTag(PersonProfileTags.menuItem(PersonProfileMenuItem.Report)).assertCountEquals(0)
                    onNodeWithTag(PersonProfileTags.menuItem(PersonProfileMenuItem.Block)).assertExists()
                }
            }
            assertEquals(if (same) 1 else 0, r.h.requests.count { it.rpcName == "team_status_board" }, "같은 그룹이면 그 그룹 현황을 한 번 받는다")
        }
    }

    // 없으면: 1:1 머리에서 디렉터리를 못 받으면 같은 그룹 사람이 '모르는 사람'처럼 보이고 신고도 못 하며, 다시 시도할 길도 없다.
    @Test
    fun conversationHeaderDirectoryFailureShowsRetryNotOutside() = runTest {
        val r = rig()
        var broken = true
        r.h.override = { req ->
            if (req.rpcName == "app_user_directory") "[" + directoryRow("u-2", "민트", listOf("g-1")) + "]" else dmRoutes(req)
        }
        r.h.overrideStatus = { req -> if (req.rpcName == "app_user_directory" && broken) 500 else null }
        r.messages.appDidBecomeActive()
        advanceUntilIdle()
        runComposeUiTest {
            setContent {
                frame {
                    com.yehsung.aingcheck.ui.screens.messages.ConversationScreen(
                        r.messages, "u-2", onBack = {}, composerState = androidx.compose.foundation.text.input.rememberTextFieldState(),
                        onLeave = {}, profile = r.deps,
                    )
                }()
            }
            settle(this@runTest)
            onNodeWithTag(MessagesTags.NAMEPLATE, useUnmergedTree = true).performClick()
            settle(this@runTest)
            onNodeWithTag(PersonProfileTags.SHEET).assertExists()
            onNodeWithTag(PersonProfileTags.RETRY).assertExists()
            onAllNodesWithTag(PersonProfileTags.TILES).assertCountEquals(0)
            val before = r.h.requests.count { it.rpcName == "app_user_directory" }
            broken = false
            onNodeWithText("다시 시도").performClick()
            settle(this@runTest)
            assertEquals(before + 1, r.h.requests.count { it.rpcName == "app_user_directory" }, "다시 시도는 디렉터리를 다시 받는다")
            onAllNodesWithTag(PersonProfileTags.RETRY).assertCountEquals(0)
            onNodeWithTag(PersonProfileTags.TILES).assertExists()
        }
    }

    /**
     * 다시 그릴 때마다 시계가 몇 ms 씩 나아가게 가라앉힌다(운영 시계는 밀리초라 다시 그릴 때마다 '지금'이 다르다). 시험 시계는 보통 멈춰 있어
     * '지금'을 열쇠로 건 효과가 거듭 도는 것을 못 잡았다(재검토 R-1).
     */
    private fun androidx.compose.ui.test.ComposeUiTest.settleDrifting(scope: TestScope) {
        repeat(10) {
            scope.testScheduler.advanceTimeBy(7)
            scope.testScheduler.advanceUntilIdle()
            waitForIdle()
        }
    }

    // 없으면: 근무 정보(그룹 현황)를 받지 못하면 프로필을 연 동안 서버를 쉬지 않고 다시 부르고 '불러오는 중' ↔ '불러오지 못했어요'가 깜박인다
    // (재검토 R-1 · 세 기기 표준 — 실패하면 자동으로 다시 부르지 않고 [다시 시도]를 눌러야만 다시 받는다).
    // ① 1:1 머리(시트가 만든 명단 — 한 번도 못 받음) ② 그룹원 화면 명단을 30분 켜 둔 뒤 열어 다시 받기가 실패(받은 뒤 실패) — 1분 틱이 지나도 그대로.
    // 기준선 ③ 갓 받은 명단으로 열고 1분 틱이 지나면 한 번 다시 받는다(주기 다시 받기는 살아 있다).
    @Test
    fun boardFailureWaitsForRetryInsteadOfRefetching() = runTest {
        /**
         * 1분 틱이 한 번 지난다(화면 시계 60초). 서버 시계는 58초만 — 받은 직후 첫 틱에서 명단 나이가 60초에 못 미쳐도(받는 데 걸린 시간만큼)
         * 그 틱에 다시 받아야 한다(여유 5초 — 아니면 2분마다가 된다).
         */
        fun androidx.compose.ui.test.ComposeUiTest.minutePasses() {
            this@runTest.testScheduler.advanceTimeBy(58_000L)
            mainClock.advanceTimeBy(60_000L)
            settleDrifting(this@runTest)
        }
        for (case in listOf("header", "members", "healthy")) {
            val r = rig()
            var broken = case == "header"
            r.h.override = { req ->
                if (req.rpcName == "app_user_directory") "[" + directoryRow("u-2", "민트", listOf("g-1")) + "]" else dmRoutes(req)
            }
            r.h.overrideStatus = { req -> if (req.rpcName == "team_status_board" && broken) 500 else null }
            fun boards() = r.h.requests.count { it.rpcName == "team_status_board" }
            r.messages.appDidBecomeActive()
            advanceUntilIdle()
            runComposeUiTest {
                if (case == "header") {
                    setContent {
                        frame {
                            com.yehsung.aingcheck.ui.screens.messages.ConversationScreen(
                                r.messages, "u-2", onBack = {}, composerState = androidx.compose.foundation.text.input.rememberTextFieldState(),
                                onLeave = {}, profile = r.deps,
                            )
                        }()
                    }
                    settle(this@runTest)
                    onNodeWithTag(MessagesTags.NAMEPLATE, useUnmergedTree = true).performClick()
                } else {
                    val members = GroupMembersStore(r.groups, "g-1")
                    setContent { frame { GroupMembersScreen(members, onBack = {}, scrollable = false, profile = r.deps) }() }
                    settle(this@runTest)
                    assertEquals(1, boards(), "시험 조립: 그룹원 화면이 들어올 때 한 번 받는다")
                    if (case == "members") {
                        this@runTest.testScheduler.advanceTimeBy(30 * 60_000L)
                        broken = true
                    }
                    onNodeWithTag(GroupManageTags.memberRow("u-2")).performClick()
                }
                settleDrifting(this@runTest)
                onNodeWithTag(PersonProfileTags.SHEET).assertExists()
                val opened = if (case == "members") 2 else 1
                assertEquals(opened, boards(), "$case: 받기에 실패한 뒤 저절로 다시 불렀다(실패하면 [다시 시도]를 기다려야 한다)")
                if (case == "header") {
                    // 1분 틱이 몇 번 지나도 한 번도 못 받은 명단은 저절로 부르지 않는다.
                    repeat(2) { minutePasses() }
                    assertEquals(opened, boards(), "한 번도 못 받은 명단을 1분 틱에 저절로 다시 불렀다")
                    onNodeWithTag(PersonProfileTags.RETRY).assertExists()
                    onAllNodesWithTag(PersonProfileTags.TILES).assertCountEquals(0)
                    // [다시 시도]를 눌러야만 다시 받는다.
                    broken = false
                    onNodeWithText("다시 시도").performClick()
                    settleDrifting(this@runTest)
                    assertEquals(opened + 1, boards(), "다시 시도는 한 번 다시 받는다")
                    onAllNodesWithTag(PersonProfileTags.RETRY).assertCountEquals(0)
                    onNodeWithTag(PersonProfileTags.TILES).assertExists()
                } else if (case == "members") {
                    // 받은 뒤 실패: 앞 값을 두고(끊김은 지금 시각으로 잰다) 1분 틱이 몇 번 지나도 거듭 부르지 않는다.
                    repeat(3) { minutePasses() }
                    onNodeWithTag(PersonProfileTags.WORK).assertTextContains("연결 끊김")
                    assertEquals(opened, boards(), "받은 뒤 실패한 명단을 1분 틱마다 저절로 다시 불렀다")
                } else {
                    minutePasses()
                    assertEquals(opened + 1, boards(), "갓 받은 명단은 1분 틱이 지나면 한 번 다시 받아야 한다")
                    minutePasses()
                    assertEquals(opened + 2, boards(), "다음 1분 틱에도 한 번 더(2분마다가 아니라)")
                }
            }
        }
    }

    // ---------------------------------------------------------------- 〔검토 C-4〕 차단 해제

    // 없으면: 차단한 사람의 ⋯ 에 [차단 해제]가 없거나, 풀어도 '차단한 사람' 꼬리표가 남고 [메시지 보내기]가 생기지 않거나, 실패가 말없이 지나간다.
    @Test
    fun unblockFromProfileClearsTagOrShowsNotice() = runTest {
        for (ok in listOf(true, false)) {
            val r = rig()
            r.h.override = { req ->
                when (req.rpcName) {
                    "list_blocks" -> """[{"user_id":"u-2","display_name":"민트","avatar_url":null}]"""
                    "unblock_user" -> if (ok) "null" else """{"message":"boom"}"""
                    else -> routes(req)
                }
            }
            if (!ok) r.h.overrideStatus = { req -> if (req.rpcName == "unblock_user") 500 else null }
            val members = GroupMembersStore(r.groups, "g-1")
            runComposeUiTest {
                setContent { frame { GroupMembersScreen(members, onBack = {}, scrollable = false, profile = r.deps) }() }
                settle(this@runTest)
                onNodeWithTag(GroupManageTags.memberRow("u-2")).performClick()
                settle(this@runTest)
                onNodeWithTag(PersonProfileTags.TAG_BLOCKED, useUnmergedTree = true).assertExists()
                onAllNodesWithTag(PersonProfileTags.MESSAGE).assertCountEquals(0)
                onNodeWithTag(PersonProfileTags.MENU).performClick()
                waitForIdle()
                onAllNodesWithTag(PersonProfileTags.menuItem(PersonProfileMenuItem.Block)).assertCountEquals(0)
                onNodeWithTag(PersonProfileTags.menuItem(PersonProfileMenuItem.Unblock)).performClick()
                waitForIdle()
                // 〔B5〕 차단 풀기 확인 = 아래 확인 시트(C20).
                onNodeWithTag(ConfirmSheetTags.SHEET).assertExists()
                onNodeWithTag(PersonProfileTags.UNBLOCK_CONFIRM).performClick()
                settle(this@runTest)
                if (ok) {
                    onAllNodesWithTag(PersonProfileTags.TAG_BLOCKED, useUnmergedTree = true).assertCountEquals(0)
                    onNodeWithTag(PersonProfileTags.MESSAGE).assertIsEnabled()
                    onAllNodesWithTag(PersonProfileTags.NOTICE).assertCountEquals(0)
                } else {
                    onNodeWithTag(PersonProfileTags.NOTICE).assertExists()
                    onNodeWithTag(PersonProfileTags.TAG_BLOCKED, useUnmergedTree = true).assertExists()
                }
            }
            assertEquals(1, r.h.requests.count { it.rpcName == "unblock_user" }, "차단 해제는 한 번 보낸다($ok)")
        }
    }

    private companion object {
        const val W = 360
        const val H = 1100
    }
}
