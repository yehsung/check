// 계약: .claude/mobile-design-1207/handoff/ios-to-android-1211.md §3(아이폰 299fbb45 · 96a50e02) · 상시 #r_HxsSbcUerv2o(두 모드 구성 하나)
// 〔새 디자인 3단계 · 메시지〕 폰 그림(isPhone) 세 화면을 두 모드로 그려 기준 그림과 대조한다 — 목록(탭 머리 · 묶음 머리 · 두 줄 줄 56 · 근무 중
// 얼굴 줄) · 1:1 대화(머리 얼굴 32 + 이름표 · 쓰기 줄 C22) · 그룹 대화방(머리 표지 32 + 'n명 · 대화방' · 방 안내 · 못 보임 사진 자리 · 쓰기 줄 C22).
// 그리고 두 모드가 같은 것을 말하는지(구성 하나) · Windows 길(isPhone 거짓)이 옛 이름표를 그대로 두는지 잰다.
// 기준 그림 = ui/snapshots/screens/messages/desktop/phone-messages-*.png. 기준선은 한 군데(글 한 줄)만 다른 장면이다.
package com.yehsung.aingcheck.ui.screens.messages

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.click
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.text.TeamChatText
import com.yehsung.aingcheck.core.session.app.ServerGate
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.me.EncodedPhoto
import com.yehsung.aingcheck.core.stores.me.PhotoEncoding
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.screens.groupchat.TeamChatRoomScreen
import com.yehsung.aingcheck.ui.screens.groups.TeamChatListSection
import com.yehsung.aingcheck.ui.screens.groups.TeamChatTags
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.screens.settingscommon.DemoFixtures
import com.yehsung.aingcheck.ui.screens.settingscommon.RepoScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenHarness
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenScene
import com.yehsung.aingcheck.ui.screens.settingscommon.ScreenTestCollation
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest

@OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
class PhoneMessagesDesignDesktopTest {
    private val art = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }

    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    // ---------------------------------------------------------------- 재료

    private val me = DemoFixtures.DEMO_USER
    private val mint = "d0000000-0000-4000-8000-0000000000b1"
    private val bori = "d0000000-0000-4000-8000-0000000000b2"
    private val lime = "d0000000-0000-4000-8000-0000000000b3"
    private val base = 1_789_621_500L - 3_600

    private class Row(val id: String, val peer: String, val name: String, val at: Long, val mine: Boolean, val body: String)

    private fun json(r: Row): String {
        val from = if (r.mine) me else r.peer
        val to = if (r.mine) r.peer else me
        return """{"id":"${r.id}","from_user":"$from","to_user":"$to","body":"${r.body}","created_at":null,"is_mine":${r.mine},""" +
            """"peer_user_id":"${r.peer}","peer_display_name":"${r.name}","peer_avatar_url":null,"created_epoch":${base + r.at},""" +
            """"read_by_peer":${if (r.mine) "true" else "null"},"unread":${if (r.mine) "null" else "false"},"kind":"message"}"""
    }

    private fun person(id: String, name: String, working: Boolean, status: String? = null): String =
        """{"user_id":"$id","display_name":"$name","avatar_url":null,"is_working":$working,"message_capable":true,"center":null,""" +
            """"status_message":${status?.let { "\"$it\"" } ?: "null"},"focus_mode":false,"team_ids":["team-1"]}"""

    private fun teamMine() =
        """{"status":"ok","mode":"group","teams":[{"team_id":"team-1","name":"아잉 데모팀","role":"member","visibility":"public","join_policy":"open",""" +
            """"admin_managed":false,"member_count":3,"member_cap":50,"weekly_goal_hours":40,"joined_at":"2026-12-01T03:00:00+00:00",""" +
            """"prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},"invite":null,"pending_requests":0,"chat_unread":0}],"requests_out":[]}"""

    private fun card(id: String, name: String, character: String) =
        """{"user_id":"$id","display_name":"$name","avatar_url":null,"character":"$character","status_message":null,"focus_mode":null,"center":null,"badge":null}"""

    private fun line(id: Long, from: String, body: String, at: String, reactions: String? = null) =
        """{"message_id":$id,"from":$from,"from_deleted":false,"body":"$body","photo":null,"created_at":"2026-12-01T00:$at""" + """Z","hidden":false""" +
            (reactions?.let { ""","reactions":$it""" } ?: "") + "}"

    /**
     * 방 한 쪽: 가나 둘 · 다라 하나 · 못 보이는 사진(모양 틀림 — 자리 상자) · 나 둘. [lastBody] 가 기준선 손잡이.
     * [reactions] 면 반응 알약을 싣는다(민트 둘째 말: 좋아요 2 · 내 하트 3 · 웃음 1 / 내 마지막 말: 확인 1).
     */
    private fun roomPage(lastBody: String, reactions: Boolean = false): String {
        val ga = card(mint, "민트", "fox")
        val da = card(bori, "보리", "aing")
        val mine = card(me, "나", "aing")
        val photo = """{"message_id":4,"from":$da,"from_deleted":false,"body":null,"photo":{"path":"u1/f1.jpg","width":640,"height":480},""" +
            """"created_at":"2026-12-01T00:05:40Z","hidden":false}"""
        return """{"status":"ok","items":[""" + listOf(
            line(1, ga, "오늘 회의 몇 시였죠?", "05:01"),
            line(2, ga, "자료는 제가 올려 둘게요", "05:20", if (reactions) REACTIONS_A else null),
            line(3, da, "세 시요!", "05:30"), photo,
            line(5, mine, "고마워요", "06:00"), line(6, mine, lastBody, "06:10", if (reactions) REACTIONS_B else null),
        ).joinToString(",") + """],"next":null}"""
    }

    private class Stores(val messages: MessagesStore, val team: TeamChatStore)

    /**
     * 메시지 스토어 + 대화방 스토어를 한 스텁 서버(group 모드)로 채운다. [openRoom] 이면 방을 미리 열어 첫 쪽을 받아 둔다(방 화면이 서도 다시 비우지 않는다).
     * [firstBody] = 민트와의 대화 첫 말 · [limeBody] = 목록 라임 줄 미리보기(기준선 손잡이).
     */
    private fun stores(
        firstBody: String = "이번 주 회의 자료 보셨어요?",
        roomLast: String = "내일 봬요",
        openRoom: Boolean = false,
        warmPeer: String? = null,
        limeBody: String = "다음 주에 봬요",
        reactions: Boolean = false,
        roomPhoto: Boolean = false,
    ): Stores {
        lateinit var out: Stores
        runTest {
            val rows = listOf(
                Row("m-1", mint, "민트", 300, mine = false, body = firstBody),
                Row("m-2", mint, "민트", 320, mine = true, body = "네 보고 있어요"),
                Row("m-3", mint, "민트", 340, mine = false, body = "고마워요!"),
                Row("b-1", bori, "보리", 200, mine = true, body = "점심 같이 먹어요"),
                Row("l-1", lime, "라임", 100, mine = false, body = limeBody),
            )
            val history = "[" + rows.sortedBy { it.at }.joinToString(",") { json(it) } + "]"
            val directory = "[" + listOf(person(mint, "민트", true, "회의 중"), person(bori, "보리", true), person(lime, "라임", false)).joinToString(",") + "]"
            val h = ScreenHarness(this, DemoFixtures(DemoFixtures.me), scenario = "me")
            h.serverMode = TestServerMode.group
            val boot = if (reactions) BOOT_REACTIONS else ServerModeFixtures.appBootstrapGroup
            h.prefs.putString(ServerGate.STORE_KEY, """{"user_id":"$me","bootstrap":$boot}""")
            h.override = { r ->
                when (r.rpcName) {
                    ServerModeFixtures.TEAM_MINE -> teamMine()
                    ServerModeFixtures.APP_BOOTSTRAP -> if (reactions) boot else null
                    "team_chat_page" -> roomPage(roomLast, reactions)
                    "team_chat_mark_read" -> """{"status":"ok"}"""
                    "team_chat_unread" ->
                        """{"status":"ok","items":[{"team_id":"team-1","unread":4,"last":{"message_id":3,"from_display_name":"보리","preview":"세 시요!","created_at":"2026-09-17T04:58:00Z"}}]}"""
                    "message_history_with_pokes" -> history
                    "message_unread_summary" -> """{"status":"ok","total":0,"peers":[]}"""
                    "app_user_directory" -> directory
                    "mark_conversation_read" -> """{"status":"ok","advanced":true,"unread":0,"poke_advanced":true,"poke_unread":0}"""
                    "message_page" -> "[]"
                    else -> if (r.method == "GET" && r.path == "/rest/v1/profiles") """[{"focus_mode":false}]""" else null
                }
            }
            val groups = GroupsStore(h.context, h.storeScope)
            val team = TeamChatStore(h.context, groups, h.storeScope)
            h.signIn()
            advanceUntilIdle()
            val messages = MessagesStore(h.context, h.storeScope, ScreenTestCollation, newLocalID = { "local-1" }, focusSendGate = true)
            messages.photoEncoder = PhotoEncoding { data -> EncodedPhoto(data, 64, 48) }
            if (roomPhoto) team.photoEncoder = messages.photoEncoder
            messages.appDidBecomeActive()
            messages.listDidAppear()
            messages.loadDirectory(force = true)
            team.listDidAppear()
            advanceUntilIdle()
            if (warmPeer != null) {
                messages.conversationDidAppear(warmPeer, "warmup")
                advanceUntilIdle()
                messages.conversationDidDisappear("warmup")
                advanceUntilIdle()
            }
            messages.listDidDisappear()
            if (openRoom) {
                team.open("team-1")
                advanceUntilIdle()
            }
            out = Stores(messages, team)
        }
        return out
    }

    private fun frame(dark: Boolean, heightDp: Int, content: @Composable () -> Unit): @Composable () -> Unit = {
        CompositionLocalProvider(LocalScreenTicking provides false) {
            ScreenScene(dark, art, Modifier.size(W.dp, heightDp.dp)) { modifier ->
                Box(modifier.background(AingTheme.colors.background)) { content() }
            }
        }
    }

    private fun listScene(s: Stores, dark: Boolean): @Composable () -> Unit = frame(dark, LIST_H) {
        MessagesListScreen(
            s.messages, onOpen = {}, onNewConversation = {}, onMegaphone = {},
            topSection = { TeamChatListSection(s.team, onOpen = {}) }, groupChat = s.team, isPhone = true,
        )
    }

    private fun conversationScene(s: Stores, dark: Boolean): @Composable () -> Unit = frame(dark, CHAT_H) {
        ConversationScreen(s.messages, mint, onBack = {}, onPickPhoto = {}, isPhone = true)
    }

    private fun roomScene(s: Stores, dark: Boolean): @Composable () -> Unit = frame(dark, CHAT_H) {
        TeamChatRoomScreen(s.team, "team-1", onBack = {}, onPickPhoto = {})
    }

    /**
     * 그릴 때마다 새로 연 방(방 화면이 내려가면 스토어가 글을 비운다 — 기준 그림은 세 번 그려 같아야 한다). [pool] 에서 한 벌씩 꺼낸다.
     */
    private fun roomScenes(dark: Boolean, roomLast: String, count: Int, reactions: Boolean = false): @Composable () -> Unit {
        val pool = ArrayDeque(List(count) { stores(roomLast = roomLast, openRoom = true, reactions = reactions) })
        return frame(dark, CHAT_H) {
            val s = androidx.compose.runtime.remember { pool.removeFirst() }
            TeamChatRoomScreen(s.team, "team-1", onBack = {}, onPickPhoto = {})
        }
    }

    // ---------------------------------------------------------------- 기준 그림(두 모드)

    private fun listShot(dark: Boolean) = W4cDesktopSnapshots.check(
        "screens/messages", "phone-messages-list-${mode(dark)}", W, LIST_H,
        listScene(stores(), dark),
        // 〔판 15〕 마지막 대화가 label3Text · 400 으로 옅어져 몇 글자 바꾼 장면은 어두운 모드 굵은 대조에 안 걸린다 — 한 줄을 통째로 길게 바꾼다.
        listScene(stores(limeBody = "다음 주 월요일 아침 회의 자료를 미리 보내 드릴게요"), dark),
    )

    private fun conversationShot(dark: Boolean) = W4cDesktopSnapshots.check(
        "screens/messages", "phone-messages-conversation-${mode(dark)}", W, CHAT_H,
        conversationScene(stores(warmPeer = mint), dark), conversationScene(stores(firstBody = "이번 주 회의 자료 봤어요?", warmPeer = mint), dark),
    )

    private fun roomShot(dark: Boolean) = W4cDesktopSnapshots.check(
        "screens/messages", "phone-messages-room-${mode(dark)}", W, CHAT_H,
        roomScenes(dark, "내일 봬요", 3), roomScenes(dark, "내일 만나요", 1),
    )

    @Test fun listDark() = listShot(true)
    @Test fun listLight() = listShot(false)
    @Test fun conversationDark() = conversationShot(true)
    @Test fun conversationLight() = conversationShot(false)
    @Test fun roomDark() = roomShot(true)
    @Test fun roomLight() = roomShot(false)

    /** 〔5절 · 아이폰 78d01286〕 반응 알약(보이는 24 · 1 테 · 내 것 강조) — 기준선은 마지막 말 한 줄. */
    private fun reactionsShot(dark: Boolean) = W4cDesktopSnapshots.check(
        "screens/messages", "phone-messages-reactions-${mode(dark)}", W, CHAT_H,
        roomScenes(dark, "내일 봬요", 3, reactions = true), roomScenes(dark, "내일 만나요", 1, reactions = true),
    )

    @Test fun reactionsDark() = reactionsShot(true)
    @Test fun reactionsLight() = reactionsShot(false)

    /** 알약 누르는 자리는 28(보이는 24 는 그 안) · 말풍선 밑 · 칩 사이 4. 두 모드 같은 자리. */
    @Test
    fun reactionChipTouchIs28AndSitsUnderTheBubble() {
        fun bounds(dark: Boolean): List<androidx.compose.ui.geometry.Rect> {
            lateinit var out: List<androidx.compose.ui.geometry.Rect>
            val s = stores(openRoom = true, reactions = true)
            runComposeUiTest {
                setContent { frame(dark, CHAT_H) { TeamChatRoomScreen(s.team, "team-1", onBack = {}, onPickPhoto = {}) }() }
                waitForIdle()
                out = listOf("thumbs_up", "heart", "laugh").map { key ->
                    onNodeWithTag(ChatReactionTags.chip("2", key), useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
                }.map { r -> androidx.compose.ui.geometry.Rect(r.left / density.density, r.top / density.density, r.right / density.density, r.bottom / density.density) }
            }
            return out
        }
        val light = bounds(false)
        light.forEach { assertEquals(28f, it.height, 0.5f, "알약 누르는 자리가 28 이 아니다: $it") }
        assertEquals(4f, light[1].left - light[0].right, 0.5f, "알약 사이가 4 가 아니다")
        assertEquals(light, bounds(true), "두 모드 알약 자리가 다르다")
    }

    // ---------------------------------------------------------------- 뜻

    /** 두 모드가 같은 글 · 같은 표식을 같은 차례로 세운다(상시 #r_HxsSbcUerv2o — 색 · 질감만 다르다). */
    @Test
    fun darkAndLightSayTheSameThings() {
        val s = stores(openRoom = true, warmPeer = mint)
        fun spoken(scene: @Composable () -> Unit): List<String> {
            lateinit var out: List<String>
            runComposeUiTest {
                setContent { scene() }
                waitForIdle()
                out = onAllNodesWithTag(MessagesTags.LIST_SCREEN, useUnmergedTree = true).fetchSemanticsNodes().flatMap { root ->
                    generateSequence(listOf(root)) { level -> level.flatMap { it.children }.ifEmpty { null } }.flatten()
                        .mapNotNull { n -> n.config.getOrNull(SemanticsProperties.Text)?.joinToString() ?: n.config.getOrNull(SemanticsProperties.ContentDescription)?.joinToString() }
                        .toList()
                }
            }
            return out
        }
        val dark = spoken(listScene(s, true))
        val light = spoken(listScene(s, false))
        assertTrue(dark.isNotEmpty(), "목록이 아무 말도 하지 않는다")
        assertEquals(dark, light)
    }

    /** 폰 목록: 탭 머리 글 · 묶음 머리 둘 · 1:1 줄 · 근무 중 머리 · 그룹 줄 사람 수 · 숫자 배지. */
    @Test
    fun phoneListShowsTheNewPieces() = runComposeUiTest {
        val s = stores()
        setContent { listScene(s, false)() }
        waitForIdle()
        onNodeWithText(MessagesListText.title).assertExists()
        onNodeWithText(TeamChatText.sectionTitle).assertExists()
        onNodeWithTag(MessagesTags.DIRECT_HEADER).assertExists()
        onNodeWithTag(MessagesTags.MEGAPHONE_BUTTON).assertExists()
        onNodeWithTag(MessagesTags.NEW_CONVERSATION_BUTTON).assertExists()
        onNodeWithTag(TeamChatTags.badge("team-1"), useUnmergedTree = true).assertExists()
        // 〔판 15 · #d_O5VZQj1ukw0m〕 목록 줄에서 그룹 인원 수는 뺀다(대화방 머리 · TalkBack 은 그대로).
        onNodeWithText(TeamChatText.memberCount(3), useUnmergedTree = true).assertDoesNotExist()
        onNodeWithText(MessagesListText.workingTitle).assertExists()
        onNodeWithTag(MessagesTags.threadRow(mint)).assertExists()
    }

    /** 폰 1:1 머리: 이름표가 머리 안(얼굴 옆)에 하나뿐이고 상태 줄에 상태메시지가 함께 · Windows 길은 옛 이름표 그대로. */
    @Test
    fun phoneHeaderHoldsTheNameplateAndWindowsKeepsTheOldOne() {
        val s = stores(warmPeer = mint)
        runComposeUiTest {
            setContent { conversationScene(s, false)() }
            waitForIdle()
            onAllNodesWithTag(MessagesTags.NAMEPLATE).fetchSemanticsNodes().also { assertEquals(1, it.size) }
            val face = onNodeWithTag(MessagesTags.HEADER_AVATAR).fetchSemanticsNode().boundsInRoot
            val plate = onNodeWithTag(MessagesTags.NAMEPLATE).fetchSemanticsNode().boundsInRoot
            assertTrue(plate.left >= face.right && plate.top < face.bottom && plate.bottom > face.top, "이름표가 얼굴 옆이 아니다($face · $plate)")
            assertEquals(32f, face.height / density.density, 0.5f, "머리 얼굴이 32 가 아니다")
            val said = onNodeWithTag(MessagesTags.NAMEPLATE).fetchSemanticsNode().config.getOrNull(SemanticsProperties.ContentDescription)?.joinToString().orEmpty()
            assertTrue(said.contains("민트") && said.contains("상태메시지 회의 중"), "이름표 읽는 말: $said")
        }
        runComposeUiTest {
            setContent { frame(false, CHAT_H) { ConversationScreen(s.messages, mint, onBack = {}) }() }
            waitForIdle()
            val face = onNodeWithTag(MessagesTags.HEADER_AVATAR).fetchSemanticsNode().boundsInRoot
            val plate = onNodeWithTag(MessagesTags.NAMEPLATE).fetchSemanticsNode().boundsInRoot
            assertTrue(plate.top >= face.bottom, "Windows 길 이름표가 얼굴 아래가 아니다")
        }
    }

    /** 폰 그룹 대화방: 머리 'n명 · 대화방' · 못 보이는 사진 자리 180×130 · 방 안내 줄. */
    @Test
    fun roomHeaderSubtitleAndPhotoPlaceholder() = runComposeUiTest {
        val s = stores(openRoom = true)
        setContent { roomScene(s, false)() }
        waitForIdle()
        onNodeWithText(TeamChatText.roomSubtitle(3), useUnmergedTree = true).assertExists()
        onNodeWithText(TeamChatText.photoRefused, useUnmergedTree = true).assertExists()
        val box = onNodeWithTag(TeamChatTags.photo(4), useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
        assertEquals(180f to 130f, (box.width / density.density) to (box.height / density.density))
        onNodeWithText(TeamChatText.noReadReceiptsNote, useUnmergedTree = true).assertExists()
    }

    // ---------------------------------------------------------------- '+' 와 글 사이(12-23 대표)

    /**
     * 〔12-23 대표 "+버튼이랑 메세지 입력 시작 부분이랑 간격이 너무 넓잖아"〕 1:1 · 그룹 두 방이 같은 자리다: '+' 누르는 자리 45.5 × 44(알약 왼쪽 끝부터) ·
     * 글은 알약 왼쪽 끝에서 45.5(보이는 '+' 획 끝에서 14) · 누르는 자리 오른쪽 끝을 눌러도 사진 고르기 · 글자리를 누르면 글칸.
     */
    @Test
    fun plusAndTextSitCloseInBothRooms() {
        for (room in listOf(false, true)) for (dark in listOf(false, true)) for (scale in listOf(1f, 1.6f)) {
            val s = if (room) stores(openRoom = true, roomPhoto = true) else stores(warmPeer = mint)
            var picked = 0
            runComposeUiTest {
                setContent {
                    CompositionLocalProvider(androidx.compose.ui.platform.LocalDensity provides androidx.compose.ui.unit.Density(2f, scale)) {
                        frame(dark, CHAT_H) {
                            if (room) TeamChatRoomScreen(s.team, "team-1", onBack = {}, onPickPhoto = { picked++ })
                            else ConversationScreen(s.messages, mint, onBack = {}, onPickPhoto = { picked++ }, isPhone = true)
                        }()
                    }
                }
                waitForIdle()
                fun box(tag: String) = onNodeWithTag(tag, useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
                val plusTag = if (room) TeamChatTags.PHOTO_BUTTON else MessagesTags.PHOTO_BUTTON
                val plus = box(plusTag)
                val field = box(if (room) TeamChatTags.COMPOSER_FIELD else MessagesTags.COMPOSER_FIELD)
                val at = "방 $room · 어두움 $dark · 글자 $scale"
                assertEquals(32f, plus.left, 1.1f, "$at '+' 자리가 알약 왼쪽 끝에서 시작하지 않는다")
                assertEquals(91f, plus.width, 0.1f, "$at '+' 누르는 폭이 45.5 가 아니다")
                assertTrue(plus.right <= field.left, "$at '+' 자리가 글칸을 덮는다")
                assertEquals(88f, plus.height, 0.1f, "$at '+' 누르는 높이가 44 가 아니다")
                assertEquals(91f, field.left - plus.left, 1.1f, "$at 글 시작이 45.5 가 아니다")
                onNodeWithTag(plusTag, useUnmergedTree = true).performTouchInput { click(androidx.compose.ui.geometry.Offset(width - 2f, height / 2f)) }
                waitForIdle()
                assertEquals(1, picked, "$at '+' 오른쪽 끝을 눌렀는데 사진 고르기가 아니다")
                val fieldTag = if (room) TeamChatTags.COMPOSER_FIELD else MessagesTags.COMPOSER_FIELD
                onNodeWithTag(fieldTag, useUnmergedTree = true).performTouchInput { click(androidx.compose.ui.geometry.Offset(2f, height / 2f)) }
                waitForIdle()
                assertEquals(1, picked, "$at 첫 글자를 눌렀는데 사진 고르기가 열렸다")
                assertEquals(true, onNodeWithTag(fieldTag, useUnmergedTree = true).fetchSemanticsNode().config.getOrNull(androidx.compose.ui.semantics.SemanticsProperties.Focused), "$at 첫 글자를 눌렀는데 글칸이 잡히지 않았다")
            }
        }
    }

    private fun mode(dark: Boolean) = if (dark) "dark" else "light"

    private companion object {
        val BOOT_REACTIONS = ServerModeFixtures.appBootstrapGroup.replace("\"avatar_folder\":true", "\"avatar_folder\":true,\"chat_reactions\":true")
        const val REACTIONS_A = """[{"key":"thumbs_up","count":2,"mine":false},{"key":"heart","count":3,"mine":true},{"key":"laugh","count":1,"mine":false}]"""
        const val REACTIONS_B = """[{"key":"check","count":1,"mine":false}]"""
        const val W = 390
        const val LIST_H = 900
        const val CHAT_H = 760
    }
}
