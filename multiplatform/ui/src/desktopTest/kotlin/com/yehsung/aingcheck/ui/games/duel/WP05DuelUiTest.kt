// 〔판 10 · WP-05〕 대결 묶음 화면 시험.
//  ① 소스 계약(주석을 걷고): 오목 대화 서랍의 입력칸 · 보내기 · 키보드 단추는 group 모드 문 안에만(legacy 는 판 9 그대로 — WBS 덧붙임 5) · 알약은 id 로.
//  ② 대화 서랍: group 은 입력칸 없이 서버 순서 알약 · 누르면 p_kind quick + p_body id · 빈 목록이면 알약 없이 한 줄. legacy 는 판 9 그대로 kind text.
//  ③ 판돈 시트: legacy(문 닫힘)는 '판돈 없이' 칸이 없다 · group(서버 0 + stake_free)은 맨 앞에 서고 루비 0 이어도 고를 수 있고
//     단추는 "판돈 없이 도전하기" · 보내면 p_stake 0 · 화면 어디에도 '+0'·'루비 0' 이 없다.
//  ④ 기다리는 방: 판돈 0 방 줄은 "판돈 없이 · 방금"(루비 그림 없이) · 방 만들기 칸의 0 은 문이 열렸을 때만.
package com.yehsung.aingcheck.ui.games.duel

import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.runDesktopComposeUiTest
import com.yehsung.aingcheck.core.session.app.GroupGates
import com.yehsung.aingcheck.core.stores.games.DuelGroupText
import com.yehsung.aingcheck.core.stores.games.GomokuPhoneText
import com.yehsung.aingcheck.core.stores.gomoku.GomokuStake
import com.yehsung.aingcheck.core.stores.gomoku.GomokuStoreHost
import com.yehsung.aingcheck.core.stores.rooms.DuelRoomServing
import com.yehsung.aingcheck.core.stores.rooms.DuelRoomStore
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.core.wire.models.AppBootstrap
import com.yehsung.aingcheck.core.wire.rooms.DuelRoomCall
import com.yehsung.aingcheck.core.wire.rooms.DuelRoomGame
import com.yehsung.aingcheck.core.wire.rooms.DuelRoomsResponse
import com.yehsung.aingcheck.ui.games.gomoku.BoardGameMe
import com.yehsung.aingcheck.ui.games.gomoku.BoardGameRig
import com.yehsung.aingcheck.ui.games.gomoku.BoardTestTheme
import com.yehsung.aingcheck.ui.games.gomoku.GOMOKU_FIXTURES
import com.yehsung.aingcheck.ui.games.gomoku.GomokuChatText
import com.yehsung.aingcheck.ui.games.gomoku.GomokuScreen
import com.yehsung.aingcheck.ui.games.gomoku.GomokuScreenTags
import com.yehsung.aingcheck.ui.games.gomoku.HAND_ME
import com.yehsung.aingcheck.ui.games.gomoku.fixtureText
import com.yehsung.aingcheck.ui.games.gomoku.handGomokuState
import com.yehsung.aingcheck.ui.games.rooms.DuelRoomsTags
import com.yehsung.aingcheck.ui.games.rooms.GamesDuelRoomsSection
import com.yehsung.aingcheck.ui.theme.SwiftStyleComments
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.cancel
import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/** 같은 호스트에 서버 문만 바꿔 끼운다(오목 스토어는 호스트의 `groupGates` 로 칩을 정한다). */
private class GatedBoardHost(base: GomokuStoreHost, override val groupGates: GroupGates) : GomokuStoreHost by base

private val groupGates = GroupGates.from("group", AppBootstrap.Features(stakeFree = true))

@OptIn(ExperimentalTestApi::class)
class WP05DuelUiTest {
    private val mp = File(requireNotNull(System.getProperty("aingcheck.mpRoot")))
    private fun code(rel: String) = SwiftStyleComments.strip(File(mp, rel).readText())

    // MARK: ① 소스 계약

    /**
     * 빠른 문구만은 **group 모드 규칙**(계약 §13-1 #17 · WBS 덧붙임 5). 오목 대화 서랍의 입력칸 · [보내기] · [키보드]는 없어진 게 아니라 **모드로 가려져**
     * 있어야 한다(legacy 는 판 9 그대로). 스토어의 자유 글 길도 group 모드에서 먼저 막힌다. 주석을 걷고 잰다.
     */
    @Test
    fun gomokuFreeTextComposerIsGatedByModeAfterCommentStripping() {
        val raw = File(mp, "ui/src/commonMain/kotlin/com/yehsung/aingcheck/ui/games/gomoku/GomokuChat.kt").readText()
        val code = SwiftStyleComments.strip(raw).filter { !it.isWhitespace() }
        // legacy 몫이 살아 있다(판 9 그대로).
        for (kept in listOf("OutlinedTextField(", "KeyboardActions(onSend={gomoku.sendChatDraft()})", "AppIcon.Keyboard", "GomokuPhoneText.chatSend")) {
            assertTrue(code.contains(kept), "legacy 자유 입력 '$kept' 가 사라졌다(판 9 와 달라졌다)")
        }
        // 그 몫은 모드 문 안에만 있다.
        assertTrue(code.contains("valgroupMode=gomoku.isGroupMode"), "서랍이 모드를 읽지 않는다")
        assertTrue(code.contains("if(expanded&&!groupMode){vallength=gomoku.chatDraftLength"), "입력칸이 group 모드 문 밖에 있다")
        assertTrue(code.contains("if(!expanded&&!groupMode){"), "[키보드] 단추가 group 모드 문 밖에 있다")
        assertEquals(1, Regex("OutlinedTextField\\(").findAll(code).count(), "입력칸이 문 밖에 하나 더 있다")
        assertTrue(code.indexOf("if(expanded&&!groupMode){") < code.indexOf("OutlinedTextField("), "입력칸이 모드 문보다 앞에 있다")
        // 알약은 스토어 목록(legacy 오목 여덟 · group 서버 목록)에서 id 로 보낸다 · group 모드만 서버 목록을 묻는다 · 빈 목록 한 줄.
        assertTrue(code.contains("gomoku.chatQuickPhrases.forEach"), "알약이 스토어 목록을 그리지 않는다")
        assertTrue(code.contains("gomoku.sendQuick(phrase.id)"), "알약이 id 로 보내지 않는다")
        assertTrue(code.contains("LaunchedEffect(gomoku,groupMode){if(groupMode)gomoku.loadQuickPhrasesIfNeeded()}"), "서랍이 group 모드에서 서버 목록을 묻지 않는다")
        assertTrue(code.contains("if(groupMode&&gomoku.chatQuickPhrases.isEmpty())StatusLine(DuelGroupText.quickPhrasesEmpty"), "빈 목록 한 줄이 없다")
        // 스토어: 자유 글 길은 group 모드에서 먼저 막히고(서버도 invalid), legacy 는 kind 'text' 그대로.
        val store = SwiftStyleComments.strip(File(mp, "core/stores/src/commonMain/kotlin/com/yehsung/aingcheck/core/stores/gomoku/GomokuStore.kt").readText())
            .filter { !it.isWhitespace() }
        val draft = store.substring(store.indexOf("funsendChatDraft(){"))
        assertTrue(draft.indexOf("if(isGroupMode){setChatNotice(DuelGroupText.quickPhrasesOnly)") in 0 until draft.indexOf("sendChat(GomokuChatKind.text,"),
            "오목 스토어의 자유 글 길이 group 모드에서 막히지 않는다")
        assertTrue(store.contains("if(isSendingChat||match==null||isGroupMode)returnfalse"), "canSendChatNow 가 group 모드를 보지 않는다")
        assertTrue(store.contains("if(chatQuickPhrases.none{it.id==id})return"), "빠른 문구가 서랍 목록 밖 코드를 보낸다")
        // 기준선: 걷기 전 원문에는 주석 속 낱말이 있어도 된다 — 걷개가 주석을 실제로 걷는다는 증거(심은 주석).
        val planted = "val a = 1 // OutlinedTextField(\n/* TextField( */ val b = 2"
        assertFalse(SwiftStyleComments.strip(planted).contains("TextField("), "주석 걷개가 주석을 걷지 않는다")
        assertTrue(SwiftStyleComments.strip("OutlinedTextField(value = x)").contains("OutlinedTextField("), "주석 걷개가 코드까지 걷는다")
    }

    @Test
    fun sixLobbiesPassTheSafetyDoorAndMatchScreensCarryTheMenu() {
        val g = "ui/src/commonMain/kotlin/com/yehsung/aingcheck/ui/games"
        val compact = { rel: String -> code(rel).filter { !it.isWhitespace() } }
        for (file in listOf("$g/gomoku/GomokuLobby.kt", "$g/chess/ChessScreen.kt", "$g/reversi/ReversiScreen.kt")) {
            assertTrue(compact(file).contains("messages=games.context.messagesSafety)"), "$file 의 기다리는 방 절에 신고 문이 없다")
        }
        for (file in listOf("$g/tetris/GamesTetrisDuelScreen.kt", "$g/crossy/GamesCrossyDuelScreen.kt", "$g/alkkagi/GamesAlkkagiScreen.kt")) {
            assertTrue(compact(file).contains("messages=store.context.messagesSafety)"), "$file 의 기다리는 방 절에 신고 문이 없다")
        }
        for (file in listOf("$g/chess/ChessScreen.kt", "$g/reversi/ReversiScreen.kt", "$g/tetris/GamesTetrisDuelMatchView.kt", "$g/crossy/GamesCrossyDuelScreen.kt", "$g/alkkagi/GamesAlkkagiScreen.kt")) {
            val c = compact(file)
            assertTrue(c.contains("DuelReportTarget.match(") && c.contains("DuelSafetyMenu(") && c.contains("DuelSafetySheets("), "$file 판 화면에 [신고]·[차단] 입구가 없다")
        }
        assertTrue(compact("$g/rooms/GamesDuelRoomsSection.kt").contains("DuelReportTarget.room(hostID,name,room.id)"), "방 줄 신고가 방 id 를 싣지 않는다")
        val phone = compact("feature/phone/src/commonMain/kotlin/com/yehsung/aingcheck/feature/phone/app/PhoneGamesContext.kt")
        assertTrue(phone.contains("overridevalmessagesSafety:com.yehsung.aingcheck.core.stores.messages.MessagesStore?get()=phone.links.messages"), "폰 문맥이 메시지 스토어를 넘기지 않는다")
    }

    /** 큐브 · 마작의 루비 칸(탁자 상금 · 판 정보 · 결과 줄)이 판돈 0 판에서 '루비 그림 + 0' 을 그리지 않는다(검토에서 찾은 자리 — 주석 걷고). */
    @Test
    fun rummyAndMahjongRubySlotsGuardStakeZero() {
        val g = "ui/src/commonMain/kotlin/com/yehsung/aingcheck/ui/games"
        val compact = { rel: String -> code(rel).filter { !it.isWhitespace() } }
        assertTrue(compact("$g/rummy/GamesRummyRoomView.kt").contains("if(GamesRummyRoomPlan.isStakeFree(room)){"), "큐브 탁자 상금이 판돈 0 을 가르지 않는다")
        val rummyResult = compact("$g/rummy/GamesRummyResultView.kt")
        assertTrue(rummyResult.contains("valnet=if(stakeFree)nullelse"), "큐브 결과 머리가 판돈 0 에서 루비 칸을 그린다")
        assertTrue(rummyResult.contains("if((stake?:1L)>0L)RubyNet("), "큐브 결과 줄이 판돈 0 에서 루비 칸을 그린다")
        assertTrue(compact("$g/mahjong/GamesMahjongResult.kt").contains("payload.match?.isVoid!=true&&!stakeFree"), "마작 결과 줄이 판돈 0 에서 루비 칸을 그린다") // 〔새 디자인 4단계〕 덮개 · 순위 줄이 같은 showsRuby 를 쓴다
        assertTrue(compact("$g/mahjong/GamesMahjongTable.kt").contains("elseif((match?.stake?:1)<=0){"), "마작 판 정보가 판돈 0 에서 루비 0 을 그린다")
    }

    // MARK: ② 대화 서랍

    private fun chatRig(gates: GroupGates?, phrases: String = """{"status":"ok","items":[{"id":"gg","text":"잘 뒀어요!"},{"id":"hi","text":"안녕하세요"}]}"""): BoardGameRig =
        BoardGameRig(me = HAND_ME) {
            respondWith("gomoku_inbox") { _, _ -> """{"status":"ok","incoming":[],"outgoing":null,"ruby_balance":100,"last_finished":null,"server_now_ms":1789547568000,"active_match_id":null}""" }
            respondWith("duel_quick_phrases") { _, _ -> phrases }
            respondWith("gomoku_chat_send") { _, _ -> """{"status":"ok","server_now_ms":1789547568000}""" }
        }.also { rig ->
            if (gates != null) rig.gomoku.attach(GatedBoardHost(rig.host, gates))
            rig.gomoku.applyState(handGomokuState(myColor = "black", turn = "white", moveCount = 1, stones = listOf(Triple(7, 7, 'b')), opponentName = "라이벌"))
        }

    @Test
    fun groupChatDrawerShowsServerPillsOnlyAndSendsTheId() = runDesktopComposeUiTest(420, 2600) {
        val rig = chatRig(groupGates)
        rig.games.appDidBecomeActive()
        setContent { BoardTestTheme { GomokuScreen(rig.games, rig.gomoku, BoardGameMe.unknown, onLeave = {}) } }
        waitForIdle(); rig.settle(); waitForIdle()
        onNodeWithTag("gomoku-chat-drawer").assertExists()
        assertEquals(0, onAllNodesWithTag(GomokuChatText.inputTag).fetchSemanticsNodes().size, "group 모드에 자유 입력칸이 섰다")
        assertEquals(0, onAllNodesWithContentDescription(GomokuPhoneText.chatWrite).fetchSemanticsNodes().size, "group 모드에 [키보드] 단추가 섰다")
        assertEquals(1, rig.server.count("duel_quick_phrases"))
        onNodeWithTag(GomokuChatText.quickTag("gg"), useUnmergedTree = true).assertExists()
        onNodeWithTag(GomokuChatText.quickTag("hi"), useUnmergedTree = true).assertExists()
        assertEquals(0, onAllNodesWithTag(GomokuChatText.quickTag("nice"), useUnmergedTree = true).fetchSemanticsNodes().size, "서버 목록 밖 알약이 섰다")
        onNodeWithText("잘 뒀어요!", useUnmergedTree = true).performClick()
        waitForIdle(); rig.settle(); waitForIdle()
        assertEquals(1, rig.server.count("gomoku_chat_send"))
        assertEquals("quick", rig.server.last("gomoku_chat_send").str("p_kind"))
        assertEquals("gg", rig.server.last("gomoku_chat_send").str("p_body"))
        rig.close()
    }

    @Test
    fun groupChatDrawerWithEmptyServerListShowsNoPillsAndOneLine() = runDesktopComposeUiTest(420, 2600) {
        val rig = chatRig(groupGates, phrases = """{"status":"ok","items":[]}""")
        rig.games.appDidBecomeActive()
        setContent { BoardTestTheme { GomokuScreen(rig.games, rig.gomoku, BoardGameMe.unknown, onLeave = {}) } }
        waitForIdle(); rig.settle(); waitForIdle()
        assertEquals(1, rig.server.count("duel_quick_phrases"))
        onNodeWithText(DuelGroupText.quickPhrasesEmpty, useUnmergedTree = true).assertExists()
        for (code in listOf("hi", "gg", "nice", "rematch")) {
            assertEquals(0, onAllNodesWithTag(GomokuChatText.quickTag(code), useUnmergedTree = true).fetchSemanticsNodes().size, "빈 목록인데 오목 여덟 '$code' 알약이 섰다")
        }
        assertEquals(0, onAllNodesWithTag(GomokuChatText.inputTag).fetchSemanticsNodes().size)
        rig.close()
    }

    /** legacy 는 판 9 그대로 — 오목 여덟 알약 · [키보드] · 입력칸 · [보내기] · kind 'text'. 서버 목록은 묻지 않는다. */
    @Test
    fun legacyChatDrawerKeepsTheFreeTextComposerLikeV9() = runDesktopComposeUiTest(420, 2600) {
        val rig = chatRig(gates = null)
        rig.games.appDidBecomeActive()
        setContent { BoardTestTheme { GomokuScreen(rig.games, rig.gomoku, BoardGameMe.unknown, onLeave = {}) } }
        waitForIdle(); rig.settle(); waitForIdle()
        assertEquals(0, rig.server.count("duel_quick_phrases"), "legacy 서랍이 서버 목록을 물었다(판 9 와 달라졌다)")
        for (code in listOf("hi", "gg", "nice", "hurry", "sorry", "think", "oops", "rematch")) {
            onNodeWithTag(GomokuChatText.quickTag(code), useUnmergedTree = true).assertExists()
        }
        assertEquals(0, onAllNodesWithText(DuelGroupText.quickPhrasesEmpty, useUnmergedTree = true).fetchSemanticsNodes().size)
        onNodeWithContentDescription(GomokuPhoneText.chatWrite).performClick()
        waitForIdle()
        onNodeWithTag(GomokuChatText.inputTag).performTextInput("잘 부탁해요")
        waitForIdle()
        onNodeWithText(GomokuPhoneText.chatSend).performClick()
        waitForIdle(); rig.settle(); waitForIdle()
        assertEquals(1, rig.server.count("gomoku_chat_send"))
        assertEquals("text", rig.server.last("gomoku_chat_send").str("p_kind"))
        assertEquals("잘 부탁해요", rig.server.last("gomoku_chat_send").str("p_body"))
        rig.close()
    }

    // MARK: ③ 판돈 시트

    private val lobbyTarget = "3e111111-0000-4000-8000-0000000000b2"

    private fun stakeRig(gates: GroupGates?): BoardGameRig = BoardGameRig(me = "00000000-0000-4000-8000-0000000000aa") {
        respondWith("gomoku_lobby") { _, _ -> fixtureText(GOMOKU_FIXTURES, "gomoku_lobby__ok") }
        respondWith("gomoku_inbox") { _, _ -> """{"status":"ok","incoming":[],"outgoing":null,"ruby_balance":0,"last_finished":null,"server_now_ms":1789547568000,"active_match_id":null}""" }
        respondWith("gomoku_challenge") { _, _ -> fixtureText(GOMOKU_FIXTURES, "gomoku_challenge__ok") }
    }.also { rig -> if (gates != null) rig.gomoku.attach(GatedBoardHost(rig.host, gates)) }

    @Test
    fun legacyStakeSheetHasNoFreeChipEvenIfServerListsZero() = runDesktopComposeUiTest(420, 2600) {
        val rig = stakeRig(gates = null)
        setContent { BoardTestTheme { GomokuScreen(rig.games, rig.gomoku, BoardGameMe.unknown, onLeave = {}) } }
        waitForIdle(); rig.settle(); waitForIdle()
        rig.gomoku.duelGroup.noteServerStakes(listOf(0, 3, 5, 10))
        onNodeWithTag(GomokuScreenTags.challenge(lobbyTarget)).performClick()
        waitForIdle()
        onNodeWithTag(GomokuScreenTags.stakeSheet).assertExists()
        onNodeWithTag(GomokuScreenTags.stakeOption(3)).assertExists()
        assertEquals(0, onAllNodesWithTag(GomokuScreenTags.stakeOption(0)).fetchSemanticsNodes().size, "문(stake_free)이 닫혔는데 '판돈 없이' 칸이 섰다")
        assertEquals(0, onAllNodesWithText(DuelGroupText.stakeFree, substring = true, useUnmergedTree = true).fetchSemanticsNodes().size)
        rig.close()
    }

    @Test
    fun groupStakeSheetLeadsWithFreeChipAndSendsZero() = runDesktopComposeUiTest(420, 2600) {
        val rig = stakeRig(gates = groupGates)
        setContent { BoardTestTheme { GomokuScreen(rig.games, rig.gomoku, BoardGameMe.unknown, onLeave = {}) } }
        waitForIdle(); rig.settle(); waitForIdle()
        rig.gomoku.duelGroup.noteServerStakes(listOf(0, 3, 5, 10))
        rig.host.rubyBalance = 0
        onNodeWithTag(GomokuScreenTags.challenge(lobbyTarget)).performClick()
        waitForIdle()
        onNodeWithTag(GomokuScreenTags.stakeSheet).assertExists()
        // 잔액 0: 판돈 칸은 막히고 '판돈 없이'는 열린다(잔액 판정 언제나 통과).
        onNodeWithTag(GomokuScreenTags.stakeOption(0)).assertIsEnabled()
        onNodeWithTag(GomokuScreenTags.stakeOption(3)).assertIsNotEnabled()
        onNodeWithText(DuelGroupText.stakeFree, useUnmergedTree = true).assertExists()
        onNodeWithText(DuelGroupText.stakeFreeSub, useUnmergedTree = true).assertExists()
        for (word in listOf("+0", "루비 0", "판돈 0", "0 걸고")) {
            assertEquals(0, onAllNodesWithText(word, substring = true, useUnmergedTree = true).fetchSemanticsNodes().size, "시트에 '$word' 가 섰다")
        }
        onNodeWithTag(GomokuScreenTags.stakeOption(0)).performClick()
        waitForIdle()
        onNodeWithText(DuelGroupText.challengeFree, useUnmergedTree = true).assertExists()
        onNodeWithTag(GomokuScreenTags.stakeSend).assertIsEnabled()
        onNodeWithTag(GomokuScreenTags.stakeSend).performClick()
        waitForIdle(); rig.settle(); waitForIdle()
        assertEquals(1, rig.server.count("gomoku_challenge"))
        assertEquals(0L, rig.server.last("gomoku_challenge").long("p_stake"), "판돈 없이를 골랐는데 다른 값이 나갔다")
        assertEquals(GomokuStake.zero, rig.gomoku.selectedStake, "다시 신청이 쓸 판돈이 0 이 아니다")
        rig.close()
    }

    // MARK: ④ 기다리는 방

    private fun roomsStore(scope: CoroutineScope, gates: GroupGates): DuelRoomStore {
        val list = """{"status":"ok","server_now_ms":1800000000000,"door_open":true,"stakes":[0,3,5,10],"my_room":null,""" +
            """"rooms":[{"id":"room-free","game":"gomoku","stake":0,"status":"open","created_ms":1800000000000,""" +
            """"host":{"user_id":"00000000-0000-4000-8000-0000000000b2","display_name":"민트별","avatar_url":null,"character":"aing"}},""" +
            """{"id":"room-five","game":"gomoku","stake":5,"status":"open","created_ms":1800000000000,""" +
            """"host":{"user_id":"00000000-0000-4000-8000-0000000000b3","display_name":"달토끼","avatar_url":null,"character":null}}]}"""
        val response = SwiftJson.decode(DuelRoomsResponse.serializer(), list)
        val service = object : DuelRoomServing {
            override suspend fun call(call: DuelRoomCall): DuelRoomsResponse = response
            override val groupGates: GroupGates get() = gates
        }
        return DuelRoomStore(scope, service, clockMs = { 1_800_000_000_000.0 }).also {
            it.sleep = { awaitCancellation() }
            it.rubyBalanceSource = { 0 }
        }
    }

    @Test
    fun stakeFreeRoomRowSaysFreeAndCreateChipFollowsTheGate() = runDesktopComposeUiTest(420, 1600) {
        val scope = CoroutineScope(SupervisorJob() + Dispatchers.Unconfined)
        val open = roomsStore(scope, groupGates)
        setContent { BoardTestTheme { GamesDuelRoomsSection(open, DuelRoomGame.gomoku) } }
        waitForIdle()
        onNodeWithTag(DuelRoomsTags.SECTION).assertExists()
        onNodeWithText("${DuelGroupText.stakeFree} · 방금", useUnmergedTree = true).assertExists()
        onNodeWithText("5 · 방금", useUnmergedTree = true).assertExists()
        assertEquals(0, onAllNodesWithText("0 · 방금", useUnmergedTree = true).fetchSemanticsNodes().size, "판돈 0 방을 '0 · 방금'으로 그렸다")
        // 판돈 없는 방은 루비 0 이어도 [참가]가 열린다 · 판돈 5 방은 막힌다.
        onNodeWithTag(DuelRoomsTags.join("room-free")).assertIsEnabled()
        onNodeWithTag(DuelRoomsTags.join("room-five")).assertIsNotEnabled()
        onNodeWithTag(DuelRoomsTags.CREATE).performClick()
        waitForIdle()
        onNodeWithTag(DuelRoomsTags.stake(0)).assertExists()
        assertEquals(listOf(0L, 3L, 5L, 10L), open.offeredStakes)
        scope.cancel()
    }

    @Test
    fun roomCreateHasNoFreeChipWhenTheGateIsClosed() = runDesktopComposeUiTest(420, 1600) {
        val scope = CoroutineScope(SupervisorJob() + Dispatchers.Unconfined)
        val closed = roomsStore(scope, GroupGates.legacyFallback)
        setContent { BoardTestTheme { GamesDuelRoomsSection(closed, DuelRoomGame.gomoku) } }
        waitForIdle()
        onNodeWithTag(DuelRoomsTags.CREATE).performClick()
        waitForIdle()
        onNodeWithTag(DuelRoomsTags.stake(3)).assertExists()
        assertEquals(0, onAllNodesWithTag(DuelRoomsTags.stake(0)).fetchSemanticsNodes().size, "문이 닫혔는데 방 만들기에 '판돈 없이'가 섰다")
        assertEquals(listOf(3L, 5L, 10L), closed.offeredStakes)
        scope.cancel()
    }
}
