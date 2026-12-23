// 계약: server-contract.md §13-7 · §3-5 · §13-6 I (g1) · WBS WP-11 시험(UI 스냅숏: 그룹별 시트 · 읽기만 대화 · 탈퇴 상대 + 화면 짝 게이트) · layout-B.md
//
// 〔판 10 · WP-11〕 데스크톱 오프스크린(java.awt.headless=true) 두 갈래 — 스토어는 ScreenHarness(진짜 세션 + 스텁 서버)로 채우고, 그리기는 그 뒤 값으로만 한다.
//  ① 스냅숏(밝음 — 세 번 그려 같다 · 골든과 같다 · 한 군데 다른 기준선은 다르다). 골든: ui/snapshots/screens/messages/desktop/.
//  ② 화면 짝 게이트: 읽기만이면 입력칸 · [보내기] · 이모티콘 · 사진 단추가 함께 꺼지고 사유 한 줄 · 탈퇴한 상대는 ⋯ 에 [차단]이 없다 · 시트의 그룹 절 머리.
// 기준선은 언제나 다른 입력이다: 같은 줄 can_send true/false · from_deleted true/false · 그룹 이름 한 글자 · legacy/group.
package com.yehsung.aingcheck.ui.screens.messages

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.groups.GroupsText
import com.yehsung.aingcheck.core.stores.me.EncodedPhoto
import com.yehsung.aingcheck.core.stores.me.PhotoEncoding
import com.yehsung.aingcheck.core.stores.messages.MessagesReachText
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.core.stores.messages.canSendPhoto
import com.yehsung.aingcheck.core.wire.models.AppUserCharacterDirectory
import com.yehsung.aingcheck.core.wire.models.AppUserCharacterRow
import com.yehsung.aingcheck.testkit.mock.ServerModeFixtures
import com.yehsung.aingcheck.testkit.mock.TestServerMode
import com.yehsung.aingcheck.ui.components.CharacterArt
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.screens.session.kit.LocalAppUserCharacters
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
import kotlin.test.assertFalse
import kotlin.test.assertTrue
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest

/** 장면 재료: 판 10 두 칸을 싣는 이력 · 명부 · 소속으로 채운 메시지 스토어(폰 조립과 같은 게이트 — 집중 · 사진). */
@OptIn(ExperimentalCoroutinesApi::class)
private object WP11Scenes {
    const val ME = DemoFixtures.DEMO_USER
    const val MINT = "d0000000-0000-4000-8000-0000000000a1"
    const val LIME = "d0000000-0000-4000-8000-0000000000a2"
    const val BORI = "d0000000-0000-4000-8000-0000000000a3"
    const val GONE = "d0000000-0000-4000-8000-0000000000a4"
    const val JADU = "d0000000-0000-4000-8000-0000000000a5"
    private const val BASE = 1_789_621_500L - 3_600

    data class Row(
        val id: String, val peer: String, val name: String?, val at: Long, val mine: Boolean, val body: String,
        val canSend: Boolean? = null, val fromDeleted: Boolean? = null,
    )

    private fun json(r: Row): String {
        fun q(v: String?) = v?.let { "\"$it\"" } ?: "null"
        val from = if (r.mine) ME else if (r.fromDeleted == true) null else r.peer
        val to = if (r.mine) r.peer else ME
        val tail = buildString {
            r.canSend?.let { append(",\"can_send\":$it") }
            r.fromDeleted?.let { append(",\"from_deleted\":$it") }
        }
        return """{"id":"${r.id}","from_user":${q(from)},"to_user":${q(to)},"body":"${r.body}","created_at":null,"is_mine":${r.mine},""" +
            """"peer_user_id":"${r.peer}","peer_display_name":${q(r.name)},"peer_avatar_url":null,"created_epoch":${BASE + r.at},""" +
            """"read_by_peer":${if (r.mine) "true" else "null"},"unread":${if (r.mine) "null" else "false"},"kind":"message"$tail}"""
    }

    fun person(id: String, name: String, working: Boolean, vararg teams: String): String =
        """{"user_id":"$id","display_name":"$name","avatar_url":null,"is_working":$working,"message_capable":true,"center":null,""" +
            """"status_message":null,"focus_mode":false,"team_ids":[${teams.joinToString(",") { "\"$it\"" }}]}"""

    fun group(id: String, name: String): String =
        """{"team_id":"$id","name":"$name","role":"member","visibility":"public","join_policy":"open","admin_managed":false,"member_count":6,""" +
            """"member_cap":50,"weekly_goal_hours":20,"invite":null,"pending_requests":0,"chat_unread":0}"""

    fun store(
        mode: TestServerMode = TestServerMode.group,
        rows: List<Row> = emptyList(),
        directory: List<String> = emptyList(),
        groups: List<String>? = null,
        warmPeer: String? = null,
    ): MessagesStore {
        lateinit var store: MessagesStore
        runTest {
            val history = "[" + rows.sortedBy { it.at }.joinToString(",") { json(it) } + "]"
            val teamMine = groups?.let { """{"status":"ok","mode":"group","teams":[${it.joinToString(",")}],"requests_out":[]}""" }
            val h = ScreenHarness(this, DemoFixtures(DemoFixtures.base))
            h.serverMode = mode
            h.override = { r ->
                when (r.rpcName) {
                    "message_history_with_pokes" -> history
                    "message_unread_summary" -> """{"status":"ok","total":0,"peers":[]}"""
                    "app_user_directory" -> "[" + directory.joinToString(",") + "]"
                    ServerModeFixtures.TEAM_MINE -> teamMine
                    "mark_conversation_read" -> """{"status":"ok","advanced":true,"unread":0,"poke_advanced":true,"poke_unread":0}"""
                    "message_page" -> "[]"
                    else -> if (r.method == "GET" && r.path == "/rest/v1/profiles") """[{"focus_mode":false}]""" else null
                }
            }
            h.signIn()
            advanceUntilIdle()
            store = MessagesStore(h.context, h.storeScope, ScreenTestCollation, newLocalID = { "local-1" }, focusSendGate = true)
            store.photoEncoder = PhotoEncoding { data -> EncodedPhoto(data, 64, 48) }
            store.appDidBecomeActive()
            store.listDidAppear()
            store.loadDirectory(force = true)
            advanceUntilIdle()
            // 대화 화면이 설 때 바꾸는 값(읽음 도장 · 사진 칸 · 명부)을 미리 굳힌다 — 그릴 때마다 같은 그림이 나오게.
            if (warmPeer != null) {
                store.conversationDidAppear(warmPeer, "warmup")
                advanceUntilIdle()
                store.conversationDidDisappear("warmup")
                advanceUntilIdle()
            }
            store.listDidDisappear()
        }
        return store
    }

    /** 대화 한 줄기(받은 말 둘 · 보낸 말 하나). 가장 최근 줄은 받은 말이다. */
    fun conversation(peer: String, name: String?, canSend: Boolean?, fromDeleted: Boolean? = null): List<Row> = listOf(
        Row("m-1", peer, name, 100, mine = false, body = "이번 주 회의 자료 보셨어요?", canSend = canSend, fromDeleted = fromDeleted),
        Row("m-2", peer, name ?: "사용자", 160, mine = true, body = "네 보고 있어요", canSend = canSend, fromDeleted = false),
        Row("m-3", peer, name, 220, mine = false, body = "고마워요!", canSend = canSend, fromDeleted = fromDeleted),
    )
}

@OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)
class WP11MessagesReachDesktopTest {
    private val art = RepoScreenArt(DesktopSnapshots.DENSITY) { DesktopSnapshots.repoImage(it) }

    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private fun frame(heightDp: Int, dark: Boolean = false, content: @Composable () -> Unit): @Composable () -> Unit = {
        CompositionLocalProvider(LocalScreenTicking provides false) {
            ScreenScene(dark, art, Modifier.size(W.dp, heightDp.dp)) { modifier ->
                Box(modifier.background(AingTheme.colors.background)) { content() }
            }
        }
    }

    /**
     * 〔판 14 · F16〕 캐릭터 표가 탈퇴한 사람(GONE)의 옛 착용값(아잉)을 아직 안다 — 그래도 탈퇴 얼굴은 '탈' 이니셜이어야 한다
     * (공용 PersonAvatar 로 그리면 아잉이 선다 · 빈 표면 둘이 같은 그림이라 못 가른다).
     */
    private fun knowsGone(content: @Composable () -> Unit): @Composable () -> Unit = {
        CompositionLocalProvider(
            LocalAppUserCharacters provides AppUserCharacterDirectory(CharacterArt.portraitIds, listOf(AppUserCharacterRow(WP11Scenes.GONE, null))),
        ) { content() }
    }

    // ---------------------------------------------------------------- 재료

    private fun sheetStore(secondGroupName: String = "주말 스터디") = WP11Scenes.store(
        directory = listOf(
            WP11Scenes.person(WP11Scenes.MINT, "민트", true, "g-1"),
            WP11Scenes.person(WP11Scenes.LIME, "라임", false, "g-1", "g-2"),
            WP11Scenes.person(WP11Scenes.BORI, "보리", true, "g-2"),
            WP11Scenes.person(WP11Scenes.JADU, "자두", false, "g-2"),
        ),
        groups = listOf(WP11Scenes.group("g-2", secondGroupName), WP11Scenes.group("g-1", "호두 연구소")),
    )

    private fun readOnlyStore(canSend: Boolean) = WP11Scenes.store(
        rows = WP11Scenes.conversation(WP11Scenes.MINT, "민트", canSend = canSend),
        directory = listOf(WP11Scenes.person(WP11Scenes.MINT, "민트", true, "team-1")),
        warmPeer = WP11Scenes.MINT,
    )

    private fun deletedStore(deleted: Boolean) = WP11Scenes.store(
        rows = WP11Scenes.conversation(WP11Scenes.GONE, if (deleted) null else "노을", canSend = !deleted, fromDeleted = deleted),
        warmPeer = WP11Scenes.GONE,
    )

    /** 목록: 읽기만 상대(민트) · 탈퇴한 상대 · 같은 그룹 상대(보리). [mintReadOnly] 가 기준선 손잡이(칩 하나). */
    private fun listStore(mintReadOnly: Boolean) = WP11Scenes.store(
        rows = listOf(
            WP11Scenes.Row("l-1", WP11Scenes.MINT, "민트", 300, mine = false, body = "다음에 또 봐요", canSend = !mintReadOnly),
            WP11Scenes.Row("l-2", WP11Scenes.GONE, null, 200, mine = false, body = "그동안 고마웠어요", canSend = false, fromDeleted = true),
            WP11Scenes.Row("l-3", WP11Scenes.BORI, "보리", 100, mine = true, body = "점심 같이 먹어요", canSend = true),
        ),
        directory = listOf(WP11Scenes.person(WP11Scenes.BORI, "보리", true, "team-1")),
    )

    // ---------------------------------------------------------------- ① 스냅숏

    /** 새 대화 시트(group): team_mine 순서 절 · 이름 · 사람 수 · 라임은 처음 겹치는 절에만. 기준선 = 첫 절 그룹 이름 한 글자. */
    @Test
    fun newConversationGroupedLight() {
        val scene = sheetStore()
        val other = sheetStore("주말 스터디반")
        W4cDesktopSnapshots.check(
            "screens/messages", "wp11-new-conversation-groups-light", W, SHEET_H,
            frame(SHEET_H) { MessagesNewConversationSheet(scene, onSelect = {}, onClose = {}) },
            frame(SHEET_H) { MessagesNewConversationSheet(other, onSelect = {}, onClose = {}) },
        )
    }

    /** 읽기만 대화: 입력칸 · 이모티콘 · 사진 · [보내기]가 꺼지고 사유 한 줄. 기준선 = 같은 줄인데 can_send=true. */
    @Test
    fun conversationReadOnlyLight() {
        val scene = readOnlyStore(canSend = false)
        val other = readOnlyStore(canSend = true)
        W4cDesktopSnapshots.check(
            "screens/messages", "wp11-conversation-read-only-light", W, CONVERSATION_H,
            frame(CONVERSATION_H) { ConversationScreen(scene, WP11Scenes.MINT, onBack = {}, composerState = rememberTextFieldState(), onPickPhoto = {}) },
            frame(CONVERSATION_H) { ConversationScreen(other, WP11Scenes.MINT, onBack = {}, composerState = rememberTextFieldState(), onPickPhoto = {}) },
            maxChangedFraction = 0.25,
        )
    }

    /** 탈퇴한 상대: 이름 '탈퇴한 사용자' · '탈' 이니셜 원(판 14 · F16) · 읽기만 줄. 기준선 = 같은 대화인데 탈퇴 아님(노을 · 같은 그룹). */
    @Test
    fun conversationDeletedPeerLight() {
        val scene = deletedStore(deleted = true)
        val other = deletedStore(deleted = false)
        W4cDesktopSnapshots.check(
            "screens/messages", "wp11-conversation-deleted-peer-light", W, CONVERSATION_H,
            frame(CONVERSATION_H) { ConversationScreen(scene, WP11Scenes.GONE, onBack = {}, composerState = rememberTextFieldState(), onPickPhoto = {}) },
            frame(CONVERSATION_H) { ConversationScreen(other, WP11Scenes.GONE, onBack = {}, composerState = rememberTextFieldState(), onPickPhoto = {}) },
            maxChangedFraction = 0.25,
        )
    }

    /** 대화 목록: 읽기만 칩(민트) · 탈퇴한 사용자 줄('탈' 이니셜 원 — 판 14 · F16). 기준선 = 민트가 같은 그룹(칩 없음). */
    @Test
    fun listReadOnlyAndDeletedRowsLight() {
        val scene = listStore(mintReadOnly = true)
        val other = listStore(mintReadOnly = false)
        W4cDesktopSnapshots.check(
            "screens/messages", "wp11-list-read-only-deleted-light", W, LIST_H,
            frame(LIST_H) { MessagesListScreen(scene, onOpen = {}, onNewConversation = {}, onMegaphone = {}) },
            frame(LIST_H) { MessagesListScreen(other, onOpen = {}, onNewConversation = {}, onMegaphone = {}) },
        )
    }

    /**
     * 〔판 14 · F16〕 어두운 모드 — 탈퇴한 상대 얼굴('탈' 이니셜 원) · 이름 · 읽기만 줄이 밝은 모드와 같은 자리 · 같은 구성(대표 상시 규칙 #r_HxsSbcUerv2o).
     * 기준선 = 같은 대화인데 탈퇴 아님.
     */
    @Test
    fun conversationDeletedPeerDark() {
        val scene = deletedStore(deleted = true)
        val other = deletedStore(deleted = false)
        W4cDesktopSnapshots.check(
            "screens/messages", "f16-conversation-deleted-peer-dark", W, CONVERSATION_H,
            knowsGone(frame(CONVERSATION_H, dark = true) { ConversationScreen(scene, WP11Scenes.GONE, onBack = {}, composerState = rememberTextFieldState(), onPickPhoto = {}) }),
            knowsGone(frame(CONVERSATION_H, dark = true) { ConversationScreen(other, WP11Scenes.GONE, onBack = {}, composerState = rememberTextFieldState(), onPickPhoto = {}) }),
            maxChangedFraction = 0.25,
        )
    }

    /** 〔판 14 · F16〕 어두운 모드 대화 목록 — 탈퇴한 사용자 줄의 '탈' 이니셜 원. 기준선 = 민트가 같은 그룹(칩 없음). */
    @Test
    fun listReadOnlyAndDeletedRowsDark() {
        val scene = listStore(mintReadOnly = true)
        val other = listStore(mintReadOnly = false)
        W4cDesktopSnapshots.check(
            "screens/messages", "f16-list-read-only-deleted-dark", W, LIST_H,
            knowsGone(frame(LIST_H, dark = true) { MessagesListScreen(scene, onOpen = {}, onNewConversation = {}, onMegaphone = {}) }),
            knowsGone(frame(LIST_H, dark = true) { MessagesListScreen(other, onOpen = {}, onNewConversation = {}, onMegaphone = {}) }),
        )
    }

    // ---------------------------------------------------------------- ② 화면 짝 게이트

    @Test
    fun readOnlyConversationTurnsEveryComposerEntryOff() {
        for (canSend in listOf(false, true)) {
            val store = readOnlyStore(canSend)
            runComposeUiTest {
                setContent { frame(CONVERSATION_H) { ConversationScreen(store, WP11Scenes.MINT, onBack = {}, composerState = rememberTextFieldState("안녕"), onPickPhoto = {}) }() }
                waitForIdle()
                val field = onNodeWithTag(MessagesTags.COMPOSER_FIELD, useUnmergedTree = true)
                val sticker = onNodeWithTag(MessagesTags.STICKER_BUTTON)
                val photo = onNodeWithTag(MessagesTags.PHOTO_BUTTON)
                val send = onNodeWithTag(MessagesTags.SEND)
                if (!canSend) {
                    field.assertIsNotEnabled()
                    sticker.assertIsNotEnabled()
                    photo.assertIsNotEnabled()
                    send.assertIsNotEnabled()
                    onNodeWithText(MessagesReachText.notSameGroupLine).assertExists()
                } else {
                    // 기준선: 같은 그룹 상대 — 넷 다 켜지고 사유 줄이 없다.
                    field.assertIsEnabled()
                    sticker.assertIsEnabled()
                    photo.assertIsEnabled()
                    send.assertIsEnabled()
                    onNodeWithText(MessagesReachText.notSameGroupLine).assertDoesNotExist()
                }
            }
            // 스토어 짝(셋)과 화면이 같은 값이다.
            assertEquals(canSend, store.canSendSticker(WP11Scenes.MINT))
            assertEquals(canSend, store.canSendPhoto(WP11Scenes.MINT))
        }
    }

    @Test
    fun deletedPeerMenuHasReportButNoBlock() {
        for (deleted in listOf(true, false)) {
            val store = deletedStore(deleted)
            runComposeUiTest {
                setContent { frame(CONVERSATION_H) { ConversationScreen(store, WP11Scenes.GONE, onBack = {}, composerState = rememberTextFieldState()) }() }
                waitForIdle()
                onNodeWithTag(MessagesTags.MORE_MENU).performClick()
                waitForIdle()
                onNodeWithTag(MessagesTags.MENU_REPORT).assertExists()
                if (deleted) {
                    onNodeWithTag(MessagesTags.MENU_BLOCK).assertDoesNotExist()
                    onNodeWithText(MessagesReachText.deletedUser, useUnmergedTree = true).assertExists()
                } else {
                    // 기준선: 탈퇴 아님 — [차단]이 선다.
                    onNodeWithTag(MessagesTags.MENU_BLOCK).assertExists()
                }
            }
            assertEquals(!deleted, store.showsBlockAction(WP11Scenes.GONE))
        }
    }

    @Test
    fun sheetShowsGroupSectionsPersonalHintOrLegacyTwoSections() {
        val grouped = sheetStore()
        runComposeUiTest {
            setContent { frame(SHEET_H) { MessagesNewConversationSheet(grouped, onSelect = {}, onClose = {}) }() }
            waitForIdle()
            onNodeWithTag(MessagesReachTags.section("g-2")).assertExists()
            onNodeWithText("주말 스터디 · 3명").assertExists()
            onNodeWithText("호두 연구소 · 1명").assertExists()
            onNodeWithText("근무 중 2").assertDoesNotExist()
        }
        val personal = WP11Scenes.store(groups = emptyList())
        runComposeUiTest {
            setContent { frame(SHEET_H) { MessagesNewConversationSheet(personal, onSelect = {}, onClose = {}) }() }
            waitForIdle()
            onNodeWithTag(MessagesReachTags.PERSONAL_DIRECTORY).assertExists()
            onNodeWithText("그룹에 들어가면 대화할 사람이 보여요").assertExists()
        }
        // 기준선: 같은 명부를 legacy 에서 — 판 9 두 묶음(team_ids 무시).
        val legacy = WP11Scenes.store(
            mode = TestServerMode.legacy,
            directory = listOf(
                WP11Scenes.person(WP11Scenes.MINT, "민트", true, "g-1"),
                WP11Scenes.person(WP11Scenes.BORI, "보리", true, "g-2"),
                WP11Scenes.person(WP11Scenes.JADU, "자두", false, "g-2"),
            ),
        )
        runComposeUiTest {
            setContent { frame(SHEET_H) { MessagesNewConversationSheet(legacy, onSelect = {}, onClose = {}) }() }
            waitForIdle()
            onNodeWithText("근무 중 2").assertExists()
            onNodeWithText(NewConversationText.othersGroup).assertExists()
            onNodeWithTag(MessagesReachTags.section("g-2")).assertDoesNotExist()
        }
        assertTrue(GroupsText.unnamedGroup.isNotEmpty())
        assertFalse(legacy.isGroupMode)
    }

    // ---------------------------------------------------------------- ③ 짝 게이트 배선(주석을 걷고 본다) · 입력줄 판정

    @Test
    fun sendEnabledHonoursTheSendBlockEvenWhileComposing() {
        assertFalse(ComposerInputRules.sendEnabled(composing = true, canSend = true, isSending = false, focusBlocked = false, sendBlocked = true))
        // 기준선: 막힘이 없으면 판 7 판정 그대로(조합 중이면 켠다).
        assertTrue(ComposerInputRules.sendEnabled(composing = true, canSend = false, isSending = false, focusBlocked = false, sendBlocked = false))
        assertEquals(
            ComposerInputRules.sendEnabled(composing = false, canSend = true, isSending = false, focusBlocked = true),
            ComposerInputRules.sendEnabled(composing = false, canSend = true, isSending = false, focusBlocked = true, sendBlocked = false),
        )
    }

    @Test
    fun screenGatesAreWiredToTheStoreSendBlock() {
        val mp = java.io.File(requireNotNull(System.getProperty("aingcheck.mpRoot")))
        fun code(rel: String) = com.yehsung.aingcheck.ui.theme.SwiftStyleComments.strip(java.io.File(mp, rel).readText()).filter { !it.isWhitespace() }
        val dir = "ui/src/commonMain/kotlin/com/yehsung/aingcheck/ui/screens/messages/"
        val composer = code(dir + "MessageComposer.kt")
        assertTrue(composer.contains("valblock=store.sendBlock(peerID)"), "입력줄이 스토어 막힘 사유를 안 본다")
        assertTrue(composer.contains("sendBlocked=block!=null"), "[보내기]가 막힘 사유와 짝이 아니다")
        assertTrue(composer.contains("StickerButton(onStickerSheet,enabled=block==null)"), "이모티콘 단추가 막힘 사유와 짝이 아니다")
        assertTrue(composer.contains("enabled=block==null,tag=MessagesTags.COMPOSER_FIELD"), "입력칸이 막힘 사유와 짝이 아니다")
        assertTrue(composer.contains("MessagesComposerRules.noticeLine(block,focus,store.sendNotices[peerID])"), "사유 줄이 막힘 사유를 먼저 보지 않는다")
        assertTrue(composer.contains("valenabled=store.canSendPhoto(peerID)"), "사진 단추가 스토어 짝 게이트를 안 본다")
        val sheets = code(dir + "MessagesSheets.kt")
        assertTrue(sheets.contains("valsections=store.directorySections(people)"), "새 대화 시트가 칸 · 이름 찾기를 지난 목록으로 묶지 않는다")
        assertTrue(sheets.contains("store.composerNotice(peerID,notice)"), "이모티콘 시트가 막힘 사유를 안 띄운다")
        val view = code(dir + "ConversationScreen.kt")
        assertTrue(view.contains("onBlock=if(canBlock)({showsBlock=true})elsenull"), "탈퇴한 상대에게 [차단]이 선다")
        assertTrue(view.contains("valcanBlock=store.showsBlockAction(peerID)"))
        val photos = code(dir + "MessagesPhotoViews.kt")
        assertTrue(photos.contains("store.composerNotice(peerID)"), "사진 미리 보기가 막힘 사유를 안 띄운다")
    }

    companion object {
        const val W = 380
        const val SHEET_H = 640
        const val CONVERSATION_H = 640
        const val LIST_H = 560
    }
}
