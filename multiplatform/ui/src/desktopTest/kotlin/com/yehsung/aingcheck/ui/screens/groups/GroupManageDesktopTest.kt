// 계약: server-contract.md §3-2(역할표 · team_update · team_rotate_code · team_requests · team_request_decide · team_leave · team_transfer_owner ·
// team_set_my_prefs) · §3-3 team_status_board · §5-1 team · §13-2 ◇38 · §13-6 A·B·K · §13-7 (g1) · WBS WP-08 시험 · layout-B.md
//
// 〔판 10 · WP-08〕 데스크톱 오프스크린(java.awt.headless=true) 두 갈래:
//  ① 스냅숏(밝음 — 세 번 그려 같다 · 골든과 같다 · 한 군데 다른 기준선은 다르다). 골든: ui/snapshots/screens/groups/desktop/.
//     그룹 설정(톱니) 그룹장 · 부그룹장 · 그룹원 · 운영자 관리(소마) + 그룹 상세(그룹장).
//  ② 화면 의미: 역할 × 단추(보임/숨김) · 그룹장 나가기 → '먼저 그룹장을 넘겨 주세요' → 고르기 → 넘기고 나가기 · 내 설정 스위치 낙관 ·
//     요청 줄 full 문구 · 초대 시트(서버 링크 그대로 공유) · team 신호 → 화면 닫힘 + 한 줄 · legacy 닫힘 + 호출 0.
// 〔판 10 · WP-22〕 계약 §13-7(11-26 서버 안정화 더함): 그룹원 화면 — 정지된 다른 그룹원만 '이용 정지' 꼬리표(정지된 내 줄 · 근무 안 보이기 줄은 없음) ·
//     초대 시트 — 코드 바꾸기 답의 invite 로 코드 · 횟수가 바뀌고 team_mine 은 다시 읽지 않는다.
package com.yehsung.aingcheck.ui.screens.groups

import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.isHeading
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.graphics.toPixelMap
import com.yehsung.aingcheck.ui.components.kit.AingSheetTags
import com.yehsung.aingcheck.ui.components.kit.ConfirmSheetTags
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.assertIsOff
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.test.runComposeUiTest
import com.yehsung.aingcheck.core.stores.groups.GroupLeaveState
import com.yehsung.aingcheck.core.stores.groups.GroupHomeText
import com.yehsung.aingcheck.core.stores.groups.GroupManageText
import com.yehsung.aingcheck.core.stores.groups.GroupMembersStore
import com.yehsung.aingcheck.core.stores.groups.GroupRequestsStore
import com.yehsung.aingcheck.core.stores.groups.GroupSettingsStore
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore
import com.yehsung.aingcheck.core.rules.text.TeamChatText
import com.yehsung.aingcheck.testkit.mock.RecordedRequest
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenArt
import com.yehsung.aingcheck.ui.screens.session.kit.ScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertIs
import kotlin.test.assertTrue

@OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
class GroupManageDesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private val me = DemoFixtures.DEMO_USER
    private val link = "https://aing-check.vercel.app/g/ABCD2345"
    private val inviteJson = """{"code":"ABCD2345","expires_at":null,"max_uses":10,"uses":3,"link":"$link"}"""

    /** 한 그룹 줄(team_mine). */
    private data class Row(
        val role: String = "owner",
        val adminManaged: Boolean = false,
        val invite: Boolean = role != "member",
        val memberCount: Int = 3,
        val pending: Int = 2,
        val showWork: Boolean = true,
        val goal: Int = 40,
        val approval: Boolean = adminManaged,
        val name: String = if (adminManaged) "소마" else "새벽반",
        val nameHidden: Boolean? = null,
    ) {
        fun json(inviteJson: String): String =
            """{"team_id":"g-1","name":"$name","role":"$role","visibility":"${if (adminManaged) "private" else "public"}",""" +
                """"join_policy":"${if (approval) "approval" else "open"}","admin_managed":$adminManaged,"member_count":$memberCount,""" +
                """"member_cap":${if (adminManaged) 200 else 50},"weekly_goal_hours":$goal,"joined_at":"2026-12-01T03:00:00+00:00",""" +
                """"prefs":{"show_work":$showWork,"notify_muted":false,"chat_muted":false,"celebrate":true},""" +
                """"invite":${if (invite && !adminManaged) inviteJson else "null"},"pending_requests":$pending,"chat_unread":4,"invite_by_members":false""" +
                (nameHidden?.let { ""","name_hidden":$it""" } ?: "") + "}"
    }

    private fun mine(vararg rows: String): String = """{"status":"ok","mode":"group","teams":[${rows.joinToString(",")}],"requests_out":[]}"""

    private fun member(id: String, name: String, role: String): String =
        """{"user_id":"$id","display_name":"$name","avatar_url":null,"character":"aing","status_message":null,"role":"$role","center":null,""" +
            """"focus_mode":false,"badge":null,"work":{"visible":true,"is_working":false,"working_since":null,"today_seconds":0,"week_seconds":0,"stale":false}}"""

    private class Rig(val h: ScreenHarness, val groups: GroupsStore, var teamMine: String) {
        /** 〔합친 뒤〕 상세 [대화방 n] 의 대화방 스토어(조립과 같은 짝 — 그룹 스토어 위). 부르지 않으면 호출 0. */
        val teamChat: TeamChatStore = TeamChatStore(h.context, groups, h.storeScope)
    }

    /** group 서버(app_bootstrap group) + 로그인 + 그룹 스토어. [extra] 는 team_mine 밖 응답(본문만 — 상태 200). */
    private fun TestScope.rig(row: Row, extra: (RecordedRequest) -> String? = { null }): Rig {
        val h = ScreenHarness(this, DemoFixtures(emptyList()))
        h.serverMode = TestServerMode.group
        lateinit var r: Rig
        h.override = { req -> if (req.rpcName == "team_mine") r.teamMine else extra(req) }
        h.signIn(me)
        val groups = GroupsStore(h.context, h.storeScope)
        r = Rig(h, groups, mine(row.json(inviteJson)))
        advanceUntilIdle()
        groups.refresh()
        advanceUntilIdle()
        check(groups.isOpen && groups.groups.size == 1) { "시험 조립: group 문 · 그룹 하나" }
        return r
    }

    private val kitArt: ScreenArt by lazy { ScreenArt.bundledOnly() }

    private fun frame(heightDp: Int, content: @Composable () -> Unit): @Composable () -> Unit =
        W4cDesktopSnapshots.frame(false, W, heightDp) { CompositionLocalProvider(LocalScreenArt provides kitArt) { content() } }

    private val noSettings = GroupSettingsActions({}, {}, {}, {})
    /** 상세 화면 문 — [대화방 n] 은 조립과 같은 한 줄(WP-12 TeamChatEntryButton). */
    private fun info(r: Rig, onChat: () -> Unit = {}) =
        GroupInfoActions({}, {}, {}, {}, {}, chatEntry = { TeamChatEntryButton(r.teamChat, "g-1", onOpen = onChat) })

    private fun ScreenHarness.groupCalls(): List<String> = requests.mapNotNull { it.rpcName }.filter { it.startsWith("team_") && it != "team_mine" }

    // ================================================================ ① 스냅숏 — 톱니(그룹 설정) 네 역할 + 상세

    private fun TestScope.settingsScene(row: Row, heightDp: Int): @Composable () -> Unit {
        val store = GroupSettingsStore(rig(row).groups, "g-1")
        return frame(heightDp) { GroupSettingsScreen(store, noSettings, scrollable = false) }
    }

    private fun TestScope.infoScene(row: Row): @Composable () -> Unit {
        val r = rig(row)
        val store = GroupSettingsStore(r.groups, "g-1")
        return frame(INFO_H) { GroupInfoScreen(store, info(r), scrollable = false) }
    }

    /** 그룹장: 나에게만 적용 + 이름 · 공개/승인/초대 허용 · 목표 · 코드 · 요청 · 그룹원 관리 · 인원 · 해산. 기준선 = 승인제 켬(스위치 하나). */
    @Test
    fun settingsOwnerLight() = runTest {
        W4cDesktopSnapshots.check(
            "screens/groups", "group-settings-owner-light", W, OWNER_H,
            settingsScene(Row(role = "owner"), OWNER_H), settingsScene(Row(role = "owner", approval = true), OWNER_H),
        )
    }

    /** 부그룹장: 이름 · 공개 · 해산 없음 — 목표 · 코드 · 요청 · 그룹원 관리(그룹원 내보내기)만. 기준선 = 내 근무 보이기 끔(스위치 하나). */
    @Test
    fun settingsDeputyLight() = runTest {
        W4cDesktopSnapshots.check(
            "screens/groups", "group-settings-deputy-light", W, DEPUTY_H,
            settingsScene(Row(role = "deputy"), DEPUTY_H), settingsScene(Row(role = "deputy", showWork = false), DEPUTY_H),
        )
    }

    /** 그룹원: 나에게만 적용 + 나가기만. 기준선 = 내 근무 보이기 끔(스위치 하나). */
    @Test
    fun settingsMemberLight() = runTest {
        W4cDesktopSnapshots.check(
            "screens/groups", "group-settings-member-light", W, MEMBER_H,
            settingsScene(Row(role = "member"), MEMBER_H), settingsScene(Row(role = "member", showWork = false), MEMBER_H),
        )
    }

    /** 운영자 관리 그룹(소마): 역할이 그룹장이어도 읽기만 — 나에게만 적용 + 나가기 + 안내 한 줄. 기준선 = 내 근무 보이기 끔. */
    @Test
    fun settingsAdminManagedLight() = runTest {
        W4cDesktopSnapshots.check(
            "screens/groups", "group-settings-admin-managed-light", W, ADMIN_H,
            settingsScene(Row(role = "owner", adminManaged = true), ADMIN_H), settingsScene(Row(role = "owner", adminManaged = true, showWork = false), ADMIN_H),
        )
    }

    /**
     * 그룹 상세(그룹장 · board 없음): 정보 판 · 내 근무 보임 띠 · 대화방 · 초대 · 요청 · 그룹원 · 설정. 기준선 = 이름 '아침반'(한 군데).
     * 〔새 디자인 2단계〕 목표 40 → 41 은 '/ 목표 41시간' 한 글자라 굵은 대조가 못 가른다 — 정보 판 이름으로 바꿨다(목표 글은 [groupHomeLight] 가 본다).
     */
    @Test
    fun infoOwnerLight() = runTest {
        W4cDesktopSnapshots.check("screens/groups", "group-info-owner-light", W, INFO_H, infoScene(Row()), infoScene(Row(name = "아침반")))
    }

    /** 〔새 디자인 2단계 · 그룹 화면〕 board 한 벌: 근무 중 셋(무대) · 쉬는 둘 · 근무를 숨긴 한 사람(순위에 없음). */
    private fun homeBoard(now: com.yehsung.aingcheck.core.wire.SwiftDate, meWorking: Boolean = true): String {
        fun since(ago: Int) = com.yehsung.aingcheck.core.wire.SwiftISO8601.format(now.addingTimeInterval(-ago.toDouble()))
        fun row(id: String, name: String, role: String, character: String, week: Long, working: Boolean, ago: Int = 4_800, visible: Boolean = true): String {
            val work = if (visible) """{"visible":true,"is_working":$working,"working_since":${if (working) "\"${since(ago)}\"" else "null"},"today_seconds":3600,"week_seconds":$week,"stale":false}"""
            else """{"visible":false,"is_working":null,"working_since":null,"today_seconds":null,"week_seconds":null,"stale":null}"""
            return """{"user_id":"$id","display_name":"$name","avatar_url":null,"character":"$character","status_message":null,"role":"$role","center":null,""" +
                """"focus_mode":null,"badge":null,"work":$work}"""
        }
        val rows = listOf(
            row("u-2", "다나", "member", "squirrel", 26 * 3600L + 5 * 60, working = true),
            row("u-3", "민준", "deputy", "shiba", 22 * 3600L + 40 * 60, working = true, ago = 1_500),
            row(me, "지우", "owner", "aing", 15 * 3600L + 48 * 60, working = meWorking, ago = 900),
            row("u-4", "하린", "member", "jellyfish", 12 * 3600L + 10 * 60, working = false),
            row("u-5", "서연", "member", "ghost", 8 * 3600L + 30 * 60, working = false),
            row("u-6", "도윤", "member", "robot", 0, working = false, visible = false),
        )
        val total = 26 * 3600L + 5 * 60 + 22 * 3600L + 40 * 60 + 15 * 3600L + 48 * 60 + 12 * 3600L + 10 * 60 + 8 * 3600L + 30 * 60
        return """{"status":"ok","team":{"team_id":"g-1","name":"새벽반","member_count":6,"my_role":"owner","week_seconds_total":$total},"members":[${rows.joinToString(",")}]}"""
    }

    private fun TestScope.homeScene(dark: Boolean, meWorking: Boolean = true): @Composable () -> Unit {
        lateinit var rig: Rig
        rig = rig(Row(memberCount = 6)) { req -> if (req.rpcName == "team_status_board") homeBoard(rig.h.context.clock.now(), meWorking) else null }
        val store = GroupSettingsStore(rig.groups, "g-1")
        val board = GroupMembersStore(rig.groups, "g-1")
        board.load()
        advanceUntilIdle()
        check(board.members.size == 6) { "시험 조립: board 여섯" }
        return W4cDesktopSnapshots.frame(dark, W, HOME_H) {
            CompositionLocalProvider(LocalScreenArt provides kitArt) { GroupInfoScreen(store, info(rig), scrollable = false, board = board) }
        }
    }

    /** 그룹 화면(새 디자인): 무대 셋 · 평균 · 3열 단추 · 순위 다섯 + 숨긴 사람 없음. 기준선 = 내가 쉬는 중(무대 둘 · 내 줄 상태). */
    @Test
    fun groupHomeLight() = runTest {
        W4cDesktopSnapshots.check("screens/groups", "group-home-light", W, HOME_H, homeScene(false), homeScene(false, meWorking = false))
    }

    @Test
    fun groupHomeDark() = runTest {
        W4cDesktopSnapshots.check("screens/groups", "group-home-dark", W, HOME_H, homeScene(true), homeScene(true, meWorking = false))
    }

    // ================================================================ ② 역할 × 단추

    @Test
    fun roleButtonsShowAndHide() = runTest {
        data class Expect(val row: Row, val shown: Set<String>, val hidden: Set<String>)
        val T = GroupManageTags
        val cases = listOf(
            Expect(
                Row(role = "owner"),
                setOf(T.ROW_INVITE, T.ROW_REQUESTS, T.MANAGE, T.ROW_NAME, T.ROW_VISIBILITY, T.TOGGLE_APPROVAL, T.TOGGLE_INVITE_BY_MEMBERS, T.ROW_GOAL, T.ROW_CODE, T.ROW_MANAGE_MEMBERS, T.DISBAND, T.LEAVE, T.PREF_CHAT),
                setOf(T.ADMIN_NOTE),
            ),
            Expect(
                Row(role = "deputy"),
                setOf(T.ROW_INVITE, T.ROW_REQUESTS, T.MANAGE, T.ROW_GOAL, T.ROW_CODE, T.ROW_MANAGE_MEMBERS, T.LEAVE),
                setOf(T.ROW_NAME, T.ROW_VISIBILITY, T.TOGGLE_APPROVAL, T.TOGGLE_INVITE_BY_MEMBERS, T.DISBAND, T.ADMIN_NOTE),
            ),
            Expect(
                Row(role = "member"),
                setOf(T.LEAVE, T.PREF_SHOW_WORK, T.PREF_NOTIFY),
                setOf(T.ROW_INVITE, T.ROW_REQUESTS, T.MANAGE, T.ROW_GOAL, T.DISBAND, T.ROW_CODE, T.ADMIN_NOTE),
            ),
            Expect(Row(role = "member", invite = true), setOf(T.ROW_INVITE, T.LEAVE), setOf(T.ROW_REQUESTS, T.MANAGE)),
            Expect(
                Row(role = "owner", adminManaged = true),
                setOf(T.LEAVE, T.ADMIN_NOTE, T.PREF_SHOW_WORK),
                setOf(T.ROW_INVITE, T.ROW_REQUESTS, T.MANAGE, T.ROW_GOAL, T.DISBAND, T.ROW_NAME),
            ),
        )
        val chat = TeamChatTags.entry("g-1")
        for (case in cases) {
            val r = rig(case.row)
            val store = GroupSettingsStore(r.groups, "g-1")
            val seen = mutableSetOf<String>()
            val all = case.shown + case.hidden + setOf(chat, T.GEAR)
            for (screen in listOf<@Composable () -> Unit>(
                { GroupInfoScreen(store, info(r), scrollable = false) },
                { GroupSettingsScreen(store, noSettings, scrollable = false) },
            )) {
                runComposeUiTest {
                    setContent { frame(TALL_H) { screen() }() }
                    waitForIdle()
                    for (tag in all) if (onAllNodesWithTag(tag, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()) seen += tag
                }
            }
            for (tag in case.shown) assertTrue(tag in seen, "${case.row}: $tag 가 보여야 한다")
            for (tag in case.hidden) assertTrue(tag !in seen, "${case.row}: $tag 는 숨어야 한다")
            assertTrue(chat in seen, "[대화방 n] 단추(team_chat 문 열림 — WP-12 입구)")
            assertTrue(T.GEAR in seen, "톱니는 모든 그룹원에게")
        }
    }

    /**
     * 〔판 13 · F25 · 대표 #d_omVfQ263wPhw〕 운영자가 이름을 가린 그룹: 상세 · 설정 두 화면에 한 줄(아이폰 1.0.24 와 같은 글). 그룹장 · 그룹원 모두.
     * 기준선: 가리지 않은 그룹(false) · 칸 없는 옛 서버(null)에는 없다.
     */
    @Test
    fun nameHiddenGroupSaysSoOnInfoAndSettings() = runTest {
        val note = "운영자가 이 그룹 이름을 가렸어요 · 그룹 밖에서는 이름이 보이지 않아요"
        for ((row, expect) in listOf(
            Row(role = "owner", nameHidden = true) to 2, Row(role = "member", nameHidden = true) to 2,
            Row(role = "owner", nameHidden = false) to 0, Row(role = "owner") to 0,
        )) {
            val store = GroupSettingsStore(rig(row).groups, "g-1")
            var seen = 0
            for (screen in listOf<@Composable () -> Unit>(
                { GroupInfoScreen(store, GroupInfoActions({}, {}, {}, {}, {}), scrollable = false) },
                { GroupSettingsScreen(store, noSettings, scrollable = false) },
            )) {
                runComposeUiTest {
                    setContent { frame(TALL_H) { screen() }() }
                    waitForIdle()
                    val nodes = onAllNodesWithTag(GroupManageTags.NAME_HIDDEN_NOTE, useUnmergedTree = true).fetchSemanticsNodes()
                    if (nodes.isNotEmpty()) {
                        seen++
                        assertTrue(onAllNodesWithText(note, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty(), "${row}: 글이 다르다")
                    }
                }
            }
            assertEquals(expect, seen, "$row")
        }
    }

    // ================================================================ ② 상세 [대화방 n] — 대화방 스토어의 안 읽은 수(합친 뒤)

    /**
     * 없으면: 상세의 대화방 입구가 team_mine 의 옛 chat_unread(4)를 그대로 말하거나(방에서 읽은 뒤에도 남는다) · 알림 끈 방을 가르지 못하거나 ·
     * 눌러도 방이 안 열린다. 대화방 스토어가 `team_chat_unread`(7)를 받으면 단추가 그 수를 말한다.
     */
    @Test
    fun infoChatEntryShowsTheChatStoreUnreadAndOpensTheRoom() = runTest {
        val r = rig(Row(role = "member")) { req ->
            if (req.rpcName == "team_chat_unread") """{"status":"ok","items":[{"team_id":"g-1","unread":7,"last":null}]}""" else null
        }
        val store = GroupSettingsStore(r.groups, "g-1")
        var opened = 0
        runComposeUiTest {
            setContent { frame(TALL_H) { GroupInfoScreen(store, info(r) { opened += 1 }, scrollable = false) }() }
            waitForIdle()
            onNodeWithTag(TeamChatTags.entry("g-1")).assert(hasContentDescription(TeamChatText.rowAccessibility("새벽반", 4, false)))
            r.teamChat.refreshUnread()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(TeamChatTags.entry("g-1")).assert(hasContentDescription(TeamChatText.rowAccessibility("새벽반", 7, false)))
            onNodeWithTag(TeamChatTags.entry("g-1")).performClick()
            assertEquals(1, opened)
        }
    }

    /**
     * 〔B7 · 새 디자인 동작 바뀜 — 대표 #d_4ipI2nzxoLHP 시안 a-group〕 그룹 화면 입구: 메뉴 줄 넷이 없어지고
     * 요청 수 = [초대] 배지 · 그룹원 = '이번 주 순위 · n명 ›' · 설정 = 머리 톱니 · 알림 켬/꺼짐 = 3열 셋째 단추(누르면 바로 저장).
     */
    @Test
    fun groupHomeEntrancesMovedToBadgeHeaderAndGear() = runTest {
        lateinit var r: Rig
        r = rig(Row(role = "owner", pending = 2)) { req ->
            if (req.rpcName == "team_set_my_prefs") """{"status":"ok","prefs":{"show_work":true,"notify_muted":true,"chat_muted":false,"celebrate":true}}""" else null
        }
        val store = GroupSettingsStore(r.groups, "g-1")
        var settings = 0
        var invite = 0
        var requests = 0
        var members = 0
        val actions = GroupInfoActions({}, { settings += 1 }, { invite += 1 }, { requests += 1 }, { members += 1 })
        runComposeUiTest {
            setContent { frame(TALL_H) { GroupInfoScreen(store, actions, scrollable = false) }() }
            waitForIdle()
            // 메뉴 줄 넷 없음(요청 줄은 그룹 설정 · 초대 시트에만).
            for (tag in listOf(GroupManageTags.ROW_REQUESTS, GroupManageTags.ROW_SETTINGS)) onAllNodesWithTag(tag).assertCountEquals(0)
            // 요청 수는 [초대] 배지로 읽힌다.
            onNodeWithTag(GroupManageTags.ROW_INVITE).assert(hasContentDescription("${GroupHomeText.invite}, ${GroupManageText.rowRequests} 2개"))
            onNodeWithTag(GroupManageTags.ROW_INVITE).performClick()
            onNodeWithTag(GroupManageTags.ROW_MEMBERS).assertTextContains("3명").performClick()
            onNodeWithTag(GroupManageTags.GEAR).performClick()
            // 알림 켬 → 꺼짐(낙관 · 저장 호출 하나).
            onNodeWithTag(GroupManageTags.NOTIFY_BUTTON).assert(hasContentDescription(GroupHomeText.notifySpoken(false))).performClick()
            waitForIdle()
            onNodeWithTag(GroupManageTags.NOTIFY_BUTTON).assert(hasContentDescription(GroupHomeText.notifySpoken(true)))
            testScheduler.advanceUntilIdle()
            waitForIdle()
        }
        assertEquals(listOf(1, 1, 0, 1), listOf(invite, members, requests, settings), "초대 · 그룹원 · (요청 줄 없음) · 톱니")
        val saves = r.h.requests.filter { it.rpcName == "team_set_my_prefs" }
        assertEquals(1, saves.size)
        assertTrue(saves.single().bodyText.contains("\"p_notify_muted\":true") || saves.single().bodyText.contains("\"notify_muted\":true"), saves.single().bodyText)
    }

    /** 기다리는 요청이 없으면 [초대]는 배지 없이 '초대' 한 낱말로 읽힌다. */
    @Test
    fun inviteWithoutPendingRequestsHasNoBadge() = runTest {
        val r = rig(Row(role = "owner", pending = 0))
        val store = GroupSettingsStore(r.groups, "g-1")
        runComposeUiTest {
            setContent { frame(TALL_H) { GroupInfoScreen(store, info(r), scrollable = false) }() }
            waitForIdle()
            onNodeWithTag(GroupManageTags.ROW_INVITE).assert(hasContentDescription(GroupHomeText.invite))
        }
    }

    // ================================================================ ② 그룹장 나가기 → 넘기기

    @Test
    fun ownerLeaveFlowPicksSuccessorThenLeaves() = runTest {
        // 하네스는 응답을 고를 때 override 를 두 번 부른다 — 횟수는 기록된 요청으로 센다(부를 때마다 세면 두 배).
        lateinit var r: Rig
        val leaves = { r.h.requests.count { it.rpcName == "team_leave" } }
        r = rig(Row(role = "owner")) { req ->
            when (req.rpcName) {
                // 〔B5 · 12-11〕 그룹원이 있는 그룹장은 첫 시트에서 바로 고르기로 간다 — 나가기는 넘긴 뒤 한 번.
                "team_leave" -> {
                    r.teamMine = mine()
                    """{"status":"ok"}"""
                }
                "team_status_board" -> """{"status":"ok","team":{"team_id":"g-1","name":"새벽반","member_count":3,"my_role":"owner"},"members":[""" +
                    member(me, "나", "owner") + "," + member("u-2", "민트", "member") + "," + member("u-3", "달토끼", "deputy") + "]}"
                "team_transfer_owner" -> """{"status":"ok"}"""
                else -> null
            }
        }
        val store = GroupSettingsStore(r.groups, "g-1")
        var closed = 0
        runComposeUiTest {
            setContent {
                frame(TALL_H) {
                    GroupGoneEffect(store) { closed += 1 }
                    GroupSettingsScreen(store, noSettings, scrollable = false)
                }()
            }
            waitForIdle()
            onNodeWithTag(GroupManageTags.LEAVE).performClick()
            waitForIdle()
            // 〔B5〕 나가기 확인 = 아래 확인 시트(C20). 〔12-11〕 그룹원이 있는 그룹장 = 아이폰과 같은 '넘긴 뒤에 나갈 수 있어요' + 주 단추 [그룹장 넘기기].
            onNodeWithTag(ConfirmSheetTags.SHEET).assertExists()
            onNodeWithTag(ConfirmSheetTags.TITLE).assertTextContains(GroupManageText.ownerMustTransferTitle)
            onNodeWithTag(ConfirmSheetTags.MESSAGE).assertDoesNotExist()
            onNodeWithTag(GroupManageTags.CONFIRM).assertTextContains(GroupManageText.transferOwner)
            assertEquals(false, isRed(onNodeWithTag(GroupManageTags.CONFIRM).captureToImage()), "넘기기로 가는 단추는 주 단추(빨강 아님)")
            onNodeWithTag(GroupManageTags.CONFIRM).performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            assertEquals(0, leaves(), "고르기 전에는 나가기를 부르지 않는다")
            assertIs<GroupLeaveState.NeedsTransfer>(store.leaveState)
            onNodeWithText(GroupManageText.pickSuccessor).assertExists()
            assertTrue(onAllNodesWithText(GroupManageText.ownerMustTransfer).fetchSemanticsNodes().isNotEmpty(), "'먼저 그룹장을 넘겨 주세요'")
            // 〔B5〕 넘길 사람 고르기도 아래 시트 — 머리는 시트 머리(heading)로 읽힌다.
            onNode(hasText(GroupManageText.ownerMustTransfer) and isHeading() and hasAnyAncestor(hasTestTag(GroupManageTags.TRANSFER_PICKER))).assertExists()
            onNodeWithTag(GroupManageTags.successor("u-2")).assertExists()
            onNodeWithTag(GroupManageTags.successor(me)).assertDoesNotExist()
            onNodeWithTag(GroupManageTags.successor("u-3")).assertExists().performClick()
            waitForIdle()
            onNodeWithText(GroupManageText.transferAndLeaveTitle("달토끼")).assertExists()
            onNodeWithTag(ConfirmSheetTags.SHEET).assertExists()
            onNodeWithTag(GroupManageTags.CONFIRM).performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            assertEquals(GroupLeaveState.Done(disbanded = false), store.leaveState)
            assertEquals(1, closed, "team_mine 에서 빠짐 → 화면 닫힘 한 번")
        }
        assertEquals(1, leaves())
        assertTrue(r.h.requests.any { it.rpcName == "team_transfer_owner" && it.bodyText == """{"p_team_id":"g-1","p_user_id":"u-3"}""" })
        assertEquals(GroupManageText.leftNotice("새벽반"), r.groups.notice)
    }

    /**
     * 〔B5 · 12-11〕 나가기 확인 갈래 셋(그룹원 · 운영자 관리 · 혼자 남은 그룹장)의 제목 · 글 · 단추 · 빨강이 아이폰 GroupsText 와 같은 말이다(인계 ios-to-android-1211).
     * 옛 길이면 혼자 남은 그룹장이 '나가기'(글 '혼자 남은 그룹이라 … · 7일 뒤 지워져요') · 운영자 관리 그룹이 일반 글이라 빨강.
     */
    @Test
    fun leaveSheetsSayWhatTheIphoneSays() = runTest {
        data class Case(val row: Row, val title: String, val body: String, val button: String)
        val cases = listOf(
            Case(Row(role = "member"), "새벽반에서 나갈까요?", GroupManageText.leaveConfirmBody, "나가기"),
            Case(Row(role = "member", adminManaged = true), "소마에서 나갈까요?", GroupManageText.adminLeaveBody, "나가기"),
            Case(Row(role = "owner", memberCount = 1), "혼자 남은 그룹이라 나가면 해산돼요", "7일 뒤 완전히 지워져요.", "나가고 해산"),
        )
        assertTrue(GroupManageText.leaveConfirmBody.startsWith("나가도 내 근무 기록은 남아요."))
        assertTrue(GroupManageText.adminLeaveBody.startsWith("운영자가 관리하는 그룹이라"))
        for (case in cases) {
            val r = rig(case.row)
            val store = GroupSettingsStore(r.groups, "g-1")
            runComposeUiTest {
                setContent { frame(TALL_H) { GroupSettingsScreen(store, noSettings, scrollable = false) }() }
                waitForIdle()
                onNodeWithTag(GroupManageTags.LEAVE).performClick()
                waitForIdle()
                onNodeWithTag(ConfirmSheetTags.TITLE).assertTextContains(case.title)
                onNodeWithTag(ConfirmSheetTags.MESSAGE).assertTextContains(case.body)
                onNodeWithTag(GroupManageTags.CONFIRM).assertTextContains(case.button)
                assertEquals(true, isRed(onNodeWithTag(GroupManageTags.CONFIRM).captureToImage()), "${case.button} 는 빨강")
            }
        }
        assertEquals("새벽반을 해산할까요?", GroupManageText.disbandConfirmTitle("새벽반"))
        assertEquals("아침조를 해산할까요?", GroupManageText.disbandConfirmTitle("아침조"))
        assertEquals("해산", GroupManageText.disbandConfirm)
        assertEquals("민트님을 내보낼까요?", GroupManageText.kickConfirmTitle("민트"))
        assertEquals("민트님 근무 기록은 남고 이 그룹에서만 빠져요. 다시 들어오려면 초대 코드가 필요해요.", GroupManageText.kickConfirmBody("민트"))
        assertEquals("민트님에게 그룹장을 넘길까요?", GroupManageText.transferConfirmTitle("민트"))
        assertEquals("넘기면 나는 부그룹장이 돼요.", GroupManageText.transferConfirmBody)
        assertEquals("넘기기", GroupManageText.transferConfirm)
    }

    /** 단추 가운데 줄의 칠이 빨강 쪽인가(위험 단추 = danger · 주 단추 = 라벤더). */
    private fun isRed(image: androidx.compose.ui.graphics.ImageBitmap): Boolean {
        val map = image.toPixelMap()
        var red = 0L
        var blue = 0L
        val y = map.height / 2
        for (x in 0 until map.width) {
            val c = map[x, y]
            red += (c.red * 255).toLong()
            blue += (c.blue * 255).toLong()
        }
        return red > blue
    }

    // ================================================================ ② 내 설정 · 요청 · 초대

    @Test
    fun myPrefSwitchIsOptimisticAndRollsBack() = runTest {
        var reply = """{"status":"ok","prefs":{"show_work":false,"notify_muted":false,"chat_muted":false,"celebrate":true}}"""
        lateinit var r: Rig
        r = rig(Row(role = "member")) { req ->
            if (req.rpcName == "team_set_my_prefs") {
                // 저장이 되면 서버(team_mine)도 그 값을 들고 온다(덮개는 따라온 뒤 걷힌다).
                if (reply.contains("\"status\":\"ok\"")) r.teamMine = mine(Row(role = "member", showWork = false).json(inviteJson))
                reply
            } else null
        }
        val store = GroupSettingsStore(r.groups, "g-1")
        runComposeUiTest {
            setContent { frame(TALL_H) { GroupSettingsScreen(store, noSettings, scrollable = false) }() }
            waitForIdle()
            onNodeWithTag(GroupManageTags.PREF_SHOW_WORK).assertIsOn().performClick()
            waitForIdle()
            onNodeWithTag(GroupManageTags.PREF_SHOW_WORK).assertIsOff()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(GroupManageTags.PREF_SHOW_WORK).assertIsOff()
            reply = """{"status":"weird"}"""
            onNodeWithTag(GroupManageTags.PREF_NOTIFY).assertIsOff().performClick()
            waitForIdle()
            onNodeWithTag(GroupManageTags.PREF_NOTIFY).assertIsOn()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(GroupManageTags.PREF_NOTIFY).assertIsOff()
            onNodeWithText(GroupManageText.prefsFailed).assertExists()
        }
    }

    @Test
    fun requestRowShowsFullText() = runTest {
        val r = rig(Row(role = "owner")) { req ->
            when (req.rpcName) {
                "team_requests" -> """{"status":"ok","items":[{"request_id":"r-1","user":{"user_id":"u-9","display_name":"구름","avatar_url":null,""" +
                    """"character":"fox","status_message":null,"focus_mode":null,"center":null,"badge":null},"created_at":"2026-09-17T05:00:00+00:00"}]}"""
                "team_request_decide" -> """{"status":"full"}"""
                else -> null
            }
        }
        val store = GroupRequestsStore(r.groups, "g-1")
        runComposeUiTest {
            setContent { frame(TALL_H) { GroupRequestsScreen(store, onBack = {}, scrollable = false) }() }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithText("구름").assertExists()
            onNodeWithTag(GroupManageTags.accept("r-1")).performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(GroupManageTags.requestNotice("r-1"), useUnmergedTree = true).assertExists()
            onNodeWithText("인원이 꽉 차서 받을 수 없어요").assertExists()
        }
    }

    @Test
    fun inviteSheetSharesServerLinkAsIs() = runTest {
        val r = rig(Row(role = "deputy"))
        val store = GroupSettingsStore(r.groups, "g-1")
        val shared = mutableListOf<String>()
        val copied = mutableListOf<String>()
        val port = object : GroupInvitePort {
            override fun share(text: String) { shared += text }
            override fun copy(text: String) { copied += text }
        }
        runComposeUiTest {
            setContent { frame(TALL_H) { GroupInviteSheet(store, port, onClose = {}) }() }
            waitForIdle()
            onNodeWithTag(GroupManageTags.INVITE_CODE).assertExists()
            onNodeWithText("10번 중 3번 썼어요").assertExists()
            onNodeWithTag(GroupManageTags.COPY).performClick()
            onNodeWithTag(GroupManageTags.SHARE).performClick()
            onNodeWithTag(GroupManageTags.ROTATE).assertExists("부그룹장은 코드를 바꾼다")
            waitForIdle()
        }
        assertEquals(listOf("ABCD2345"), copied)
        assertEquals(listOf("아잉체크 ‘새벽반’ 그룹에 초대해요\n$link\n초대 코드 ABCD2345"), shared, "링크는 서버 값 그대로")

        val plain = GroupSettingsStore(rig(Row(role = "member")).groups, "g-1")
        runComposeUiTest {
            setContent { frame(TALL_H) { GroupInviteSheet(plain, port, onClose = {}) }() }
            waitForIdle()
            onNodeWithText(GroupManageText.inviteStaffOnly).assertExists()
            onNodeWithTag(GroupManageTags.SHARE).assertDoesNotExist()
        }
        val soma = GroupSettingsStore(rig(Row(role = "owner", adminManaged = true)).groups, "g-1")
        runComposeUiTest {
            setContent { frame(TALL_H) { GroupInviteSheet(soma, port, onClose = {}) }() }
            waitForIdle()
            onNodeWithText(GroupManageText.inviteUnavailable).assertExists()
            onNodeWithTag(GroupManageTags.SHARE).assertDoesNotExist()
        }
    }

    /** B안 초대 시트: 인원 · 승인 받고 들이기 스위치(그룹장) · 가입 요청 목록(그룹장 · 부그룹장 — 승인제이거나 기다리는 요청이 있을 때). */
    @Test
    fun inviteSheetCarriesApprovalSwitchAndRequestList() = runTest {
        val requestsJson = """{"status":"ok","items":[{"request_id":"r-1","user":{"user_id":"u-9","display_name":"구름","avatar_url":null,""" +
            """"character":"fox","status_message":null,"focus_mode":null,"center":null,"badge":null},"created_at":"2026-09-17T05:00:00+00:00"}]}"""
        val port = GroupInvitePort.None
        fun TestScope.sheet(row: Row): Pair<Rig, Pair<GroupSettingsStore, GroupRequestsStore>> {
            val r = rig(row) { req ->
                when (req.rpcName) {
                    "team_requests" -> requestsJson
                    "team_request_decide" -> """{"status":"ok"}"""
                    "team_update" -> """{"status":"ok"}"""
                    else -> null
                }
            }
            return r to (GroupSettingsStore(r.groups, "g-1") to GroupRequestsStore(r.groups, "g-1"))
        }

        // 그룹장 · 승인제: 스위치 + 요청 목록 → [받기].
        val (owner, ownerStores) = sheet(Row(role = "owner", approval = true))
        runComposeUiTest {
            setContent { frame(TALL_H) { GroupInviteSheet(ownerStores.first, port, onClose = {}, requests = ownerStores.second) }() }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithText("인원 3 / 50명").assertExists()
            onNodeWithTag(GroupManageTags.INVITE_APPROVAL).assertIsOn()
            onNodeWithText(GroupManageText.inviteApprovalNote).assertDoesNotExist()
            onNodeWithTag(GroupManageTags.INVITE_REQUESTS).assertExists()
            onNodeWithText("구름").assertExists()
            onNodeWithTag(GroupManageTags.accept("r-1")).performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(GroupManageTags.INVITE_APPROVAL).performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
        }
        assertTrue(owner.h.requests.any { it.rpcName == "team_request_decide" && it.bodyText == """{"p_request_id":"r-1","p_approve":true}""" })
        assertTrue(owner.h.requests.any { it.rpcName == "team_update" && it.bodyText == """{"p_team_id":"g-1","p_patch":{"join_policy":"open"}}""" })

        // 부그룹장 · 승인제: 스위치 없음(그룹장 몫) — 안내 한 줄 + 요청 목록.
        val (_, deputyStores) = sheet(Row(role = "deputy", approval = true))
        runComposeUiTest {
            setContent { frame(TALL_H) { GroupInviteSheet(deputyStores.first, port, onClose = {}, requests = deputyStores.second) }() }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(GroupManageTags.INVITE_APPROVAL).assertDoesNotExist()
            onNodeWithText(GroupManageText.inviteApprovalNote).assertExists()
            onNodeWithText("구름").assertExists()
        }

        // 그룹원(초대 허용) · 승인제: 코드만 — 요청 목록 없음 · team_requests 0.
        val (member, memberStores) = sheet(Row(role = "member", invite = true, approval = true))
        runComposeUiTest {
            setContent { frame(TALL_H) { GroupInviteSheet(memberStores.first, port, onClose = {}, requests = memberStores.second) }() }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(GroupManageTags.SHARE).assertExists()
            onNodeWithTag(GroupManageTags.INVITE_REQUESTS).assertDoesNotExist()
            onNodeWithTag(GroupManageTags.INVITE_APPROVAL).assertDoesNotExist()
        }
        assertEquals(emptyList(), member.h.groupCalls(), "그룹원 시트는 관리 RPC 를 부르지 않는다")

        // 그룹장 · 바로 들어옴 · 기다리는 요청 0: 요청 목록 없음 · team_requests 0.
        val (open, openStores) = sheet(Row(role = "owner", approval = false, pending = 0))
        runComposeUiTest {
            setContent { frame(TALL_H) { GroupInviteSheet(openStores.first, port, onClose = {}, requests = openStores.second) }() }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(GroupManageTags.INVITE_APPROVAL).assertIsOff()
            onNodeWithTag(GroupManageTags.INVITE_REQUESTS).assertDoesNotExist()
        }
        assertEquals(emptyList(), open.h.groupCalls())
    }

    /** 정지된 그룹장: 관리 몫 · 초대 · 요청 입구가 모두 숨고 안내 한 줄 — 나가기 · 나에게만 적용은 그대로(계약 §2 SF-07). */
    @Test
    fun suspendedOwnerSeesNoManagement() = runTest {
        val suspended = com.yehsung.aingcheck.testkit.mock.ServerModeFixtures.appBootstrapGroup
            .replace("\"suspended\":null", "\"suspended\":{\"until\":null,\"reason\":\"운영 정책\"}")
        val r = rig(Row(role = "owner")) { req -> if (req.rpcName == "app_bootstrap") suspended else null }
        check(r.h.context.serverGate.isSuspended) { "시험 조립: 정지" }
        val store = GroupSettingsStore(r.groups, "g-1")
        runComposeUiTest {
            setContent { frame(TALL_H) { GroupSettingsScreen(store, noSettings, scrollable = false) }() }
            waitForIdle()
            onNodeWithTag(GroupManageTags.SUSPENDED_NOTE).assertExists()
            onNodeWithTag(GroupManageTags.MANAGE).assertDoesNotExist()
            onNodeWithTag(GroupManageTags.DISBAND).assertDoesNotExist()
            onNodeWithTag(GroupManageTags.LEAVE).assertExists()
            onNodeWithTag(GroupManageTags.PREF_SHOW_WORK).assertExists()
        }
        runComposeUiTest {
            setContent { frame(TALL_H) { GroupInfoScreen(store, info(r), scrollable = false) }() }
            waitForIdle()
            onNodeWithTag(GroupManageTags.ROW_INVITE).assertDoesNotExist()
            onNodeWithTag(GroupManageTags.ROW_REQUESTS).assertDoesNotExist()
            onNodeWithTag(GroupManageTags.ROW_MEMBERS).assertExists()
            onNodeWithTag(TeamChatTags.entry("g-1")).assertExists() // 읽기는 그대로 — 보내기는 방이 끈다(WP-12)
        }
        runComposeUiTest {
            setContent { frame(TALL_H) { GroupInviteSheet(store, GroupInvitePort.None, onClose = {}) }() }
            waitForIdle()
            onNodeWithText(GroupManageText.inviteSuspended).assertExists()
            onNodeWithTag(GroupManageTags.SHARE).assertDoesNotExist()
        }
        assertEquals(emptyList(), r.h.groupCalls())
    }

    // ================================================================ 〔WP-22〕 정지된 그룹원 · 코드 바꾸기 답

    private fun boardRow(id: String, name: String, role: String, suspended: Boolean?, visible: Boolean): String {
        val flag = suspended?.let { ""","suspended":$it""" } ?: ""
        val work = if (visible) """{"visible":true,"is_working":true,"working_since":"2026-12-01T01:00:00Z","today_seconds":3600,"week_seconds":7200,"stale":false}"""
        else """{"visible":false,"is_working":null,"working_since":null,"today_seconds":null,"week_seconds":null,"stale":null}"""
        return """{"user_id":"$id","display_name":"$name","avatar_url":null,"character":"aing","status_message":null,"role":"$role","center":null,""" +
            """"focus_mode":null,"badge":null$flag,"work":$work}"""
    }

    /**
     * 없으면: 정지된 그룹원이 여느 그룹원처럼 보이거나(꼬리표 없음), 정지된 내가 내 줄에 '이용 정지'를 보거나, 근무를 안 보이게 고른 사람이 정지로 잘못 보인다.
     * 정지된 다른 그룹원만 꼬리표 · 그 줄 메뉴에는 넘기기가 없다(그룹장 시점).
     */
    @Test
    fun membersScreenTagsOnlySuspendedOthers() = runTest {
        val r = rig(Row(role = "owner")) { req ->
            if (req.rpcName == "team_status_board") {
                """{"status":"ok","team":{"team_id":"g-1","name":"새벽반","member_count":4,"my_role":"owner"},"members":[""" +
                    boardRow(me, "나", "owner", suspended = true, visible = true) + "," +
                    boardRow("u-2", "민트", "member", suspended = false, visible = true) + "," +
                    boardRow("u-3", "달토끼", "member", suspended = true, visible = false) + "," +
                    boardRow("u-4", "숨김", "member", suspended = null, visible = false) + "]}"
            } else {
                null
            }
        }
        val members = GroupMembersStore(r.groups, "g-1")
        runComposeUiTest {
            setContent { frame(TALL_H) { GroupMembersScreen(members, onBack = {}, scrollable = false) }() }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(GroupManageTags.memberRow("u-3")).assertExists()
            onNodeWithTag(GroupManageTags.memberSuspended("u-3"), useUnmergedTree = true).assertExists()
            for (id in listOf(me, "u-2", "u-4")) {
                onNodeWithTag(GroupManageTags.memberRow(id)).assertExists()
                onNodeWithTag(GroupManageTags.memberSuspended(id), useUnmergedTree = true).assertDoesNotExist()
            }
            assertEquals(1, onAllNodesWithText(GroupManageText.suspendedMember, useUnmergedTree = true).fetchSemanticsNodes().size, "꼬리표는 한 줄에만")
        }
        assertEquals(listOf(com.yehsung.aingcheck.core.stores.groups.GroupMemberAction.Kick), members.actionsFor(members.members.single { it.userId == "u-3" }))
    }

    /**
     * 〔새 디자인 2단계 · 그룹 화면〕 없으면: 그룹 화면이 순위 · 그룹 평균 · 무대를 그리려고 board 를 여러 번 읽거나(인원 · 역할이 그대로인데),
     * board 를 넘기지 않은 화면(시험 · 미리보기)이 서버를 부른다. 그룹원 화면과 같은 스토어 · 같은 때 — 한 번만.
     */
    @Test
    fun infoReadsTheBoardOnceOnlyWhenGiven() = runTest {
        val r = rig(Row(role = "member")) { req ->
            if (req.rpcName == "team_status_board") {
                """{"status":"ok","team":{"team_id":"g-1","name":"새벽반","member_count":2,"my_role":"member","week_seconds_total":7200},"members":[""" +
                    boardRow(me, "나", "member", suspended = null, visible = true) + "," + boardRow("u-2", "민트", "member", suspended = null, visible = true) + "]}"
            } else {
                null
            }
        }
        val store = GroupSettingsStore(r.groups, "g-1")
        runComposeUiTest {
            setContent { frame(TALL_H) { GroupInfoScreen(store, info(r), scrollable = false) }() }
            testScheduler.advanceUntilIdle()
            waitForIdle()
        }
        assertEquals(emptyList(), r.h.groupCalls(), "board 를 넘기지 않으면 부르지 않는다")
        val board = GroupMembersStore(r.groups, "g-1")
        runComposeUiTest {
            setContent { frame(TALL_H) { GroupInfoScreen(store, info(r), scrollable = false, board = board) }() }
            testScheduler.advanceUntilIdle()
            waitForIdle()
        }
        assertEquals(listOf("team_status_board"), r.h.groupCalls())
        assertEquals(listOf(me, "u-2"), board.members.map { it.userId })
        assertEquals(7200L, board.weekSecondsTotal, "그룹 평균의 서버 합(team.week_seconds_total)")
    }

    /** 없으면: 코드를 바꾼 뒤 시트가 옛 코드 · 횟수를 그대로 보이거나, 새 링크를 받으려 team_mine 을 또 읽는다(계약 §13-7 — 답에 invite). */
    /**
     * 〔B5 · 대표 #d_UZXsEuAZkARC〕 그룹원 ⋯ 메뉴 · 내보내기 확인 · 코드 바꾸기가 가운데 창이 아니라 아래 시트다. 고르는 것 · 결과 · 문구는 그대로:
     * 메뉴 '취소' = 아무것도 안 부름 · 내보내기 확인 '취소' = 안 부름 · 코드 바꾸기 확인 = 고른 만료 · 횟수로 team_rotate_code 한 번.
     */
    // 〔B11b〕 없으면: 이름 · 목표 · 공개가 다시 카드 안 바로 고치기로 돌아가거나 · 시트가 서버에 옛 값 · 틀린 갈래를 보내거나 · 저장 뒤 시트가 남는다.
    @Test
    fun nameGoalVisibilityOpenSmallSheets() = runTest {
        val r = rig(Row(role = "owner")) { req -> if (req.rpcName == "team_update") """{"status":"ok"}""" else null }
        val store = GroupSettingsStore(r.groups, "g-1")
        fun updates() = r.h.requests.filter { it.rpcName == "team_update" }.map { it.bodyText }
        runComposeUiTest {
            setContent { frame(TALL_H) { GroupSettingsScreen(store, noSettings, scrollable = false) }() }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            // 카드 안 바로 고치기 칸은 없다 — 줄만(값을 오른쪽에).
            onAllNodesWithTag(GroupManageTags.NAME_FIELD).assertCountEquals(0)
            onAllNodesWithTag(GroupManageTags.TOGGLE_PUBLIC).assertCountEquals(0)
            onNode(hasText("새벽반") and hasAnyAncestor(hasTestTag(GroupManageTags.ROW_NAME))).assertExists()
            onNode(hasText(GroupManageText.visibilityPublic) and hasAnyAncestor(hasTestTag(GroupManageTags.ROW_VISIBILITY))).assertExists()
            onNode(hasText(GroupManageText.goalHours(40)) and hasAnyAncestor(hasTestTag(GroupManageTags.ROW_GOAL))).assertExists()

            // 이름: 줄 → 시트 → 고쳐 저장 → team_update 이름 · 시트 닫힘.
            onNodeWithTag(GroupManageTags.ROW_NAME).performClick()
            waitForIdle()
            onNodeWithTag(GroupManageTags.NAME_SHEET).assertExists()
            onNodeWithTag(GroupManageTags.NAME_FIELD).performTextReplacement("아침반")
            waitForIdle()
            onNodeWithTag(GroupManageTags.NAME_SAVE).performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            assertTrue(updates().any { it == """{"p_team_id":"g-1","p_patch":{"name":"아침반"}}""" }, "이름 시트가 보낸 값: ${updates()}")
            onAllNodesWithTag(GroupManageTags.NAME_SHEET).assertCountEquals(0)

            // 목표: 줄 → 시트 → + 한 번 → 저장 → 41시간 · 시트 닫힘.
            onNodeWithTag(GroupManageTags.ROW_GOAL).performClick()
            waitForIdle()
            onNodeWithTag(GroupManageTags.GOAL).assertExists()
            onNode(hasContentDescription("늘리기") and hasAnyAncestor(hasTestTag(GroupManageTags.GOAL))).performClick()
            waitForIdle()
            onNodeWithTag(GroupManageTags.GOAL_SAVE).performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            assertTrue(updates().any { it.contains("41") && it.contains("weekly_goal") }, "목표 시트가 보낸 값: ${updates()}")
            onAllNodesWithTag(GroupManageTags.GOAL).assertCountEquals(0)

            // 공개 → 비공개: 줄 → 확인 시트(비공개로 바꿀까요?) → [비공개로 바꾸기] → visibility private.
            onNodeWithTag(GroupManageTags.ROW_VISIBILITY).performClick()
            waitForIdle()
            onNodeWithTag(ConfirmSheetTags.SHEET).assertExists()
            onNodeWithText(GroupManageText.makePrivateTitle).assertExists()
            onNodeWithTag(GroupManageTags.CONFIRM).performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            assertTrue(updates().any { it == """{"p_team_id":"g-1","p_patch":{"visibility":"private"}}""" }, "공개 시트가 보낸 값: ${updates()}")
        }
    }

    @Test
    fun memberMenuKickConfirmAndRotateAreBottomSheets() = runTest {
        val r = rig(Row(role = "owner")) { req ->
            when (req.rpcName) {
                "team_status_board" -> """{"status":"ok","team":{"team_id":"g-1","name":"새벽반","member_count":2,"my_role":"owner"},"members":[""" +
                    member(me, "나", "owner") + "," + member("u-2", "민트", "member") + "]}"
                "team_rotate_code" -> """{"status":"ok","invite_code":"NEWC0DE2","invite":{"code":"NEWC0DE2","expires_at":null,"max_uses":10,"uses":0,"link":"https://aing-check.vercel.app/g/NEWC0DE2"}}"""
                else -> null
            }
        }
        val members = GroupMembersStore(r.groups, "g-1")
        runComposeUiTest {
            setContent { frame(TALL_H) { GroupMembersScreen(members, onBack = {}, scrollable = false) }() }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(GroupManageTags.memberMenu("u-2"), useUnmergedTree = true).performClick()
            waitForIdle()
            onNodeWithTag(AingSheetTags.SHEET).assertExists()
            onNode(hasText(GroupManageText.memberActionsTitle("민트")) and isHeading()).assertExists()
            onNodeWithTag(AingSheetTags.CANCEL).performClick()
            waitForIdle()
            onNodeWithTag(AingSheetTags.SHEET).assertDoesNotExist()
            onNodeWithTag(GroupManageTags.memberMenu("u-2"), useUnmergedTree = true).performClick()
            waitForIdle()
            onNodeWithTag(GroupManageTags.memberAction(com.yehsung.aingcheck.core.stores.groups.GroupMemberAction.Kick)).performClick()
            waitForIdle()
            onNodeWithTag(AingSheetTags.SHEET).assertDoesNotExist()
            onNodeWithTag(ConfirmSheetTags.SHEET).assertExists()
            onNodeWithTag(GroupManageTags.CONFIRM_CANCEL).performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(ConfirmSheetTags.SHEET).assertDoesNotExist()
        }
        assertEquals(listOf("team_status_board"), r.h.groupCalls().distinct(), "취소만 눌렀다 — 관리 RPC 없음")

        val store = GroupSettingsStore(r.groups, "g-1")
        runComposeUiTest {
            setContent { frame(TALL_H) { GroupInviteSheet(store, GroupInvitePort.None, onClose = {}) }() }
            waitForIdle()
            onNodeWithTag(GroupManageTags.ROTATE).performClick()
            waitForIdle()
            onNodeWithTag(ConfirmSheetTags.SHEET).assertExists()
            onNodeWithTag(GroupManageTags.ROTATE_DIALOG).assertExists()
            onNodeWithTag(GroupManageTags.CONFIRM_CANCEL).performClick()
            waitForIdle()
            onNodeWithTag(ConfirmSheetTags.SHEET).assertDoesNotExist()
            onNodeWithTag(GroupManageTags.ROTATE).performClick()
            waitForIdle()
            onNodeWithTag(GroupManageTags.expiryChoice(7)).performClick()
            onNodeWithTag(GroupManageTags.usesChoice(10L)).performClick()
            onNodeWithTag(GroupManageTags.CONFIRM).performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithTag(ConfirmSheetTags.SHEET).assertDoesNotExist()
        }
        val rotate = r.h.requests.filter { it.rpcName == "team_rotate_code" }
        assertEquals(1, rotate.size, "취소는 안 부르고 확인만 한 번")
        val body = rotate.single().bodyText.orEmpty()
        assertTrue("\"p_max_uses\":10" in body && "\"p_expires_at\":\"" in body, "고른 만료(7일 뒤 날짜) · 10번이 그대로 간다: $body")
    }

    @Test
    fun inviteSheetShowsRotatedInviteWithoutTeamMine() = runTest {
        val rotated = """{"code":"NEWC0DE2","expires_at":null,"max_uses":5,"uses":0,"link":"https://aing-check.vercel.app/g/NEWC0DE2"}"""
        val r = rig(Row(role = "deputy")) { req ->
            if (req.rpcName == "team_rotate_code") """{"status":"ok","invite_code":"NEWC0DE2","invite":$rotated}""" else null
        }
        val store = GroupSettingsStore(r.groups, "g-1")
        val mines = r.h.requests.count { it.rpcName == "team_mine" }
        runComposeUiTest {
            setContent { frame(TALL_H) { GroupInviteSheet(store, GroupInvitePort.None, onClose = {}) }() }
            waitForIdle()
            onNodeWithText("10번 중 3번 썼어요").assertExists()
            store.rotateCode(expiresInDays = null, maxUses = 5)
            testScheduler.advanceUntilIdle()
            waitForIdle()
            onNodeWithText("NEWC0DE2", useUnmergedTree = true).assertExists()
            onNodeWithText("5번 중 0번 썼어요").assertExists()
            onNodeWithText("10번 중 3번 썼어요").assertDoesNotExist()
        }
        assertEquals(mines, r.h.requests.count { it.rpcName == "team_mine" }, "team_mine 다시 읽기 0회")
        assertEquals(listOf("team_rotate_code"), r.h.groupCalls())
    }

    // ================================================================ ② team 신호 → 닫힘 · legacy

    @Test
    fun teamSignalClosesOpenScreensWithOneLine() = runTest {
        val r = rig(Row(role = "member")) { req ->
            if (req.rpcName == "team_status_board") """{"status":"ok","members":[${member(me, "나", "member")}]}""" else null
        }
        val settings = GroupSettingsStore(r.groups, "g-1")
        val members = GroupMembersStore(r.groups, "g-1")
        var closed = 0
        runComposeUiTest {
            setContent {
                frame(TALL_H) {
                    GroupGoneEffect(settings) { closed += 1 }
                    GroupGoneEffect(members) { closed += 1 }
                    GroupMembersScreen(members, onBack = {}, scrollable = false)
                }()
            }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            assertEquals(0, closed)
            r.teamMine = mine() // 내보내짐 · 해산
            r.groups.handleTeamSignal()
            testScheduler.advanceUntilIdle()
            waitForIdle()
            assertEquals(2, closed, "열린 그룹 화면이 모두 닫힌다")
        }
        assertEquals("‘새벽반’ 그룹에서 나가게 됐어요 · 개인으로 돌아왔어요", r.groups.notice, "한 줄(고른 그룹 — 자세한 줄을 덮지 않음)")
    }

    @Test
    fun legacyClosesImmediatelyWithZeroCalls() = runTest {
        val h = ScreenHarness(this, DemoFixtures(emptyList()))
        h.override = { req ->
            if (req.rpcName == "team_mine") """{"status":"ok","mode":"legacy","teams":[${Row(role = "owner").json(inviteJson)}],"requests_out":[]}""" else null
        }
        h.signIn(me)
        val groups = GroupsStore(h.context, h.storeScope)
        advanceUntilIdle()
        val store = GroupSettingsStore(groups, "g-1")
        var closed = 0
        runComposeUiTest {
            setContent {
                frame(TALL_H) {
                    GroupGoneEffect(store) { closed += 1 }
                    GroupSettingsScreen(store, noSettings, scrollable = false)
                }()
            }
            testScheduler.advanceUntilIdle()
            waitForIdle()
            assertEquals(1, closed, "legacy = 그룹 화면 숨김(열려도 바로 닫힘)")
            onNodeWithTag(GroupManageTags.LEAVE).performClick()
            waitForIdle()
            onNodeWithTag(GroupManageTags.CONFIRM).performClick()
            testScheduler.advanceUntilIdle()
            waitForIdle()
        }
        assertEquals(emptyList(), h.groupCalls(), "legacy 에서 새 그룹 RPC 0")
        assertIs<GroupLeaveState.Idle>(store.leaveState)
        assertEquals(null, groups.notice, "되돌리는 날은 나가게 된 것이 아니다")
    }

    companion object {
        const val W = 380
        const val OWNER_H = 1360
        const val DEPUTY_H = 880
        const val MEMBER_H = 520
        const val ADMIN_H = 600
        const val INFO_H = 760
        const val HOME_H = 1040
        const val TALL_H = 2600
    }
}
